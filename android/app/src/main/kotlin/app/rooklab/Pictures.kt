package app.rooklab

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Parcelable
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import kotlin.concurrent.thread

/**
 * Takes pictures from other apps, and gives them some. The other side is in lib/pictures/picture_channel.dart.
 */
class Pictures(private val activity: Activity) {
    /** What another app has shared, until somebody asks for it. It need not be anything that can be read. */
    private var waiting: Uri? = null
    private var channel: MethodChannel? = null

    fun listen(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "app.rooklab/pictures").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "paste" -> read(onClipboard(), result)
                    "copy" -> inBackground(result) {
                        val file = keep(call.argument("png")!!, "clipboard", "position.png")
                        clipboard().setPrimaryClip(
                            ClipData.newUri(activity.contentResolver, "position", file),
                        )
                        true
                    }
                    "share" -> inBackground(result) {
                        share(keep(call.argument("png")!!, "given", call.argument("name")!!))
                    }
                    "take" -> {
                        read(waiting, result)
                        waiting = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** The app was opened with this [intent], or was open already. */
    fun receive(intent: Intent) {
        if (intent.action != ARRIVE) return
        // From the list of apps, Android opens the app again with what it was opened with first.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        waiting = intent.data ?: Uri.EMPTY
        channel?.invokeMethod("arrive", null)
    }

    private fun clipboard() =
        activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager

    private fun onClipboard(): Uri? {
        val clip = clipboard().primaryClip ?: return null
        val isPicture = clip.description.filterMimeTypes("image/*") != null
        return if (isPicture && clip.itemCount > 0) clip.getItemAt(0).uri else null
    }

    private fun read(picture: Uri?, result: MethodChannel.Result) {
        if (picture == null) return result.success(null)
        // It can be on the internet.
        inBackground(result) {
            // Any other kind of address could lead to a file of this app.
            if (picture.scheme != ContentResolver.SCHEME_CONTENT) throw IOException("This is no picture")
            val stream = activity.contentResolver.openInputStream(picture)
                ?: throw IOException("The other app does not answer")
            mapOf("bytes" to stream.use(::readPicture))
        }
    }

    /** Another app can send a film, or go on without end. That would take all the memory. */
    private fun readPicture(stream: InputStream): ByteArray {
        val bytes = ByteArrayOutputStream()
        val part = ByteArray(64 * 1024)
        while (true) {
            val count = stream.read(part)
            if (count < 0) return bytes.toByteArray()
            bytes.write(part, 0, count)
            if (bytes.size() > LARGEST) throw IOException("This is too large for a picture")
        }
    }

    /**
     * Puts a picture where other apps may read it, for as long as they are allowed to. It stays there until the next one
     * in the same [place]: what was copied can still be pasted after another one was shared.
     */
    private fun keep(png: ByteArray, place: String, name: String): Uri {
        val folder = File(activity.cacheDir, "shared/$place")
        folder.deleteRecursively()
        folder.mkdirs()
        val file = File(folder, name)
        file.writeBytes(png)
        return FileProvider.getUriForFile(activity, "${activity.packageName}.shared", file)
    }

    private fun share(picture: Uri) {
        val intent = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, picture)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // Android shows the picture above the apps.
        intent.clipData = ClipData.newRawUri(null, picture)
        activity.startActivity(Intent.createChooser(intent, null))
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(if (it is Unit) null else it) },
                    { result.error("failed", it.message, null) },
                )
            }
        }
    }

    companion object {
        /** What [ReceiveActivity] tells [MainActivity]. */
        const val ARRIVE = "app.rooklab.ARRIVE"

        private const val LARGEST = 64 * 1024 * 1024
    }
}

/**
 * Is there when somebody shares a picture with this app, and hands it on.
 *
 * Android starts it among the windows of the other app. If that were [MainActivity], there could be two of it at the
 * same time, which would write to the same files.
 */
class ReceiveActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val arrival = Intent(this, MainActivity::class.java)
            .setAction(Pictures.ARRIVE)
            .setData(picture())
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
        try {
            startActivity(Intent(arrival).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        } catch (error: SecurityException) {
            // This one may not read it, so it cannot hand that on. The app says so when it tries.
            startActivity(arrival)
        }
        finish()
    }

    /** Null if there is none. Another app can put anything there, also what this one does not know. */
    private fun picture(): Uri? = try {
        @Suppress("DEPRECATION")
        intent.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM) as? Uri
    } catch (error: RuntimeException) {
        null
    }
}
