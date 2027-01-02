package app.rooklab

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    /** What to write to the file that the user is choosing, and whom to tell. */
    private var unsaved: Pair<ByteArray, MethodChannel.Result>? = null

    private val updates = Updates(this)
    private val crashes = Crashes(this)
    private val pictures = Pictures(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before Flutter is loaded, because that can go wrong too.
        Crashes.watch(this)
        super.onCreate(savedInstanceState)
        // When Android has closed the app in between, that was there before.
        if (savedInstanceState == null) pictures.receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        pictures.receive(intent)
    }

    // On Android 15 and older, Flutter closes the app when the user goes back from the first screen.
    // Newer versions leave the app in the background, so do that.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(false)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The other side is in lib/chessboard/edge_pieces.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.rooklab/back_gesture")
            .setMethodCallHandler { call, result ->
                if (call.method == "exclude") {
                    excludeFromBackGesture(call.arguments())
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        updates.listen(flutterEngine.dartExecutor.binaryMessenger)
        crashes.listen(flutterEngine.dartExecutor.binaryMessenger)
        pictures.listen(flutterEngine.dartExecutor.binaryMessenger)
        // The other side is in lib/storage/files.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.rooklab/files")
            .setMethodCallHandler { call, result ->
                if (call.method == "save") {
                    askWhereToSave(call.argument("name")!!, call.argument("bytes")!!, result)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun askWhereToSave(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (unsaved != null) {
            result.error("busy", "The user is choosing a file already", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, name)
        unsaved = bytes to result
        try {
            startActivityForResult(intent, SAVE_REQUEST)
        } catch (error: ActivityNotFoundException) {
            unsaved = null
            result.error("unavailable", error.message, null)
        }
    }

    @Deprecated("Flutter's activity has nothing newer")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (bytes, result) = unsaved ?: return
        unsaved = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        // The file can be on the internet.
        thread {
            val failure = try {
                val stream = contentResolver.openOutputStream(uri, "wt")
                    ?: throw IOException("The file cannot be written")
                stream.use { it.write(bytes) }
                null
            } catch (error: Exception) {
                error
            }
            runOnUiThread {
                if (failure == null) {
                    result.success(true)
                } else {
                    result.error("failed", failure.message, null)
                }
            }
        }
    }

    /** Swipes that start in one of the [areas] are for the app, and do not lead back. */
    private fun excludeFromBackGesture(areas: List<List<Int>>?) {
        // Older versions do not have the gesture.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        findViewById<View>(FLUTTER_VIEW_ID)?.systemGestureExclusionRects =
            areas.orEmpty().map { (left, top, right, bottom) -> Rect(left, top, right, bottom) }
    }

    private companion object {
        const val SAVE_REQUEST = 7301
    }
}
