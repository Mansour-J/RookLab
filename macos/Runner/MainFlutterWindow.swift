import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Any smaller and there is no room for a usable board.
    self.contentMinSize = NSSize(width: 360, height: 480)

    // The size that it has on Windows and Linux, unless the screen is smaller.
    var size = NSSize(width: 1280, height: 720)
    if let screen = NSScreen.main {
      let room = self.contentRect(forFrameRect: screen.visibleFrame).size
      size = NSSize(width: min(size.width, room.width), height: min(size.height, room.height))
    }
    self.setContentSize(size)
    self.center()
    // From the second time on, as it was. macOS sees to it that it is on a screen.
    self.setFrameAutosaveName("Main")

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Opens the page of a new version in the browser. The other side is in lib/updates/open_page.dart.
    FlutterMethodChannel(
      name: "app.rooklab/updates", binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { call, result in
      guard call.method == "open",
        let arguments = call.arguments as? [String: Any],
        let address = (arguments["address"] as? String).flatMap({ URL(string: $0) })
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(NSWorkspace.shared.open(address))
    }

    super.awakeFromNib()
  }
}
