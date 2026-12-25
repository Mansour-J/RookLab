package app.rooklab

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // On Android 15 and older, Flutter closes the app when the user goes back from the first screen,
    // and the game on the board is lost. Newer versions leave the app in the background, so do that.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(false)
}
