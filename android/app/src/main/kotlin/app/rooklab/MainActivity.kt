package app.rooklab

import android.graphics.Rect
import android.os.Build
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
    }

    /** Swipes that start in one of the [areas] are for the app, and do not lead back. */
    private fun excludeFromBackGesture(areas: List<List<Int>>?) {
        // Older versions do not have the gesture.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        findViewById<View>(FLUTTER_VIEW_ID)?.systemGestureExclusionRects =
            areas.orEmpty().map { (left, top, right, bottom) -> Rect(left, top, right, bottom) }
    }
}
