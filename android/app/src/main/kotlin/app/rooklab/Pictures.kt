package app.rooklab

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/**
 * Takes pictures from other apps, and gives them some. The other side is in lib/pictures/picture_channel.dart.
 */
class Pictures(private val activity: Activity) {
    /** What another app has shared, until somebody asks for it. */
    private var waiting: Uri? = null
    private var channel: MethodChannel? = null

    fun listen(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "app.rooklab/pictures").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "paste" -> read(onClipboard(), result)
                    "copy" -> inBackground(result) {
                        val file = keep(call.argument("png")!!, "position.png")
                        clipboard().setPrimaryClip(
                            ClipData.newUri(activity.contentResolver, "position", file),
                        )
                        true
                    }
                    "share" -> inBackground(result) {
                        share(keep(call.argument("png")!!, call.argument("name")!!))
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
        waiting = intent.data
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
        // Any other kind of address could lead to a file of this app.
        if (picture?.scheme != "content") return result.success(null)
        // It can be on the internet.
        inBackground(result) {
            activity.contentResolver.openInputStream(picture)?.use { mapOf("bytes" to it.readBytes()) }
        }
    }

    /** Puts a picture where other apps may read it, for as long as they are allowed to. */
    private fun keep(png: ByteArray, name: String): Uri {
        val folder = File(activity.cacheDir, "shared")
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
        @Suppress("DEPRECATION")
        val picture = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Pictures.ARRIVE)
                .setData(picture)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                ),
        )
        finish()
    }
}
