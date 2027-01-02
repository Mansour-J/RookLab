import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // Somebody opens a picture with this app.
  override func application(_ application: NSApplication, open urls: [URL]) {
    super.application(application, open: urls)
    if let file = urls.first(where: \.isFileURL), let picture = try? Data(contentsOf: file) {
      (mainFlutterWindow as? MainFlutterWindow)?.pictures.receive(picture)
    }
  }
}
