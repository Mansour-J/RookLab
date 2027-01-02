import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  let pictures = Pictures()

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

    pictures.listen(to: flutterViewController.engine.binaryMessenger)
    registerForDraggedTypes([.fileURL, .png, .tiff])

    super.awakeFromNib()
  }

  // Somebody drags something over the window.
  @objc func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    return .copy
  }

  @objc func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let picture = Pictures.picture(on: sender.draggingPasteboard) else { return false }
    pictures.receive(picture)
    return true
  }
}

/// Takes pictures from other apps, and gives them some. The other side is in lib/pictures/picture_channel.dart.
class Pictures {
  /// The content of a file that came from another app, until somebody asks for it.
  private var waiting: Data?
  private var channel: FlutterMethodChannel?

  func listen(to messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "app.rooklab/pictures", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "paste":
        result(Self.answer(Self.picture(on: .general)))
      case "copy":
        let arguments = call.arguments as? [String: Any]
        guard let png = (arguments?["png"] as? FlutterStandardTypedData)?.data else {
          result(false)
          return
        }
        NSPasteboard.general.clearContents()
        result(NSPasteboard.general.setData(png, forType: .png))
      case "take":
        result(Self.answer(self?.waiting))
        self?.waiting = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func receive(_ picture: Data) {
    waiting = picture
    channel?.invokeMethod("arrive", arguments: nil)
  }

  private static func answer(_ picture: Data?) -> [String: Any]? {
    return picture.map { ["bytes": FlutterStandardTypedData(bytes: $0)] }
  }

  /// What is in a file. That is nothing if it cannot be read, or is as large as a film, and then the app says so.
  static func content(of file: URL) -> Data {
    let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    return size > 200 * 1024 * 1024 ? Data() : (try? Data(contentsOf: file)) ?? Data()
  }

  /// A file that was copied or dropped comes first: some apps add a picture of its icon.
  static func picture(on pasteboard: NSPasteboard) -> Data? {
    let files = pasteboard.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    if let file = files?.first as? URL { return content(of: file) }
    if let png = pasteboard.data(forType: .png) { return png }
    return pasteboard.data(forType: .tiff)
      .flatMap { NSBitmapImageRep(data: $0) }?
      .representation(using: .png, properties: [:])
  }
}
