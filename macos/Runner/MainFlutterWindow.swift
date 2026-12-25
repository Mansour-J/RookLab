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

    super.awakeFromNib()
  }
}
