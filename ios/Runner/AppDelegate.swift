import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let fileSaver = FileSaver()
  let pictures = Pictures()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The sounds of the app go along with music that is playing, and the silent switch turns them off.
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    fileSaver.listen(to: messenger)
    pictures.listen(to: messenger)
    // Opens the page of a new version in the browser. The other side is in lib/updates/open_page.dart.
    FlutterMethodChannel(name: "app.rooklab/updates", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "open",
          let arguments = call.arguments as? [String: Any],
          let address = (arguments["address"] as? String).flatMap({ URL(string: $0) })
        else {
          result(FlutterMethodNotImplemented)
          return
        }
        UIApplication.shared.open(address) { result($0) }
      }
  }
}

/// What the user sees now, to show something in front of it.
private func topScreen() -> UIViewController? {
  let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
  var screen = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
  while let next = screen?.presentedViewController { screen = next }
  return screen
}

/// Takes pictures from other apps, and gives them some. The other side is in lib/pictures/picture_channel.dart.
class Pictures {
  /// A file that another app has given to this one, until somebody asks for it.
  private var waiting: UIOpenURLContext?
  private var channel: FlutterMethodChannel?

  func listen(to messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "app.rooklab/pictures", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [weak self] call, result in
      let arguments = call.arguments as? [String: Any]
      let png = (arguments?["png"] as? FlutterStandardTypedData)?.data
      switch (call.method, png) {
      case ("paste", _):
        result(Self.onClipboard.map { ["bytes": FlutterStandardTypedData(bytes: $0)] })
      case ("copy", let png?):
        UIPasteboard.general.setData(png, forPasteboardType: "public.png")
        result(true)
      case ("share", let png?):
        Self.share(png, as: arguments?["name"] as? String ?? "position.png", result: result)
      case ("take", _):
        result(self?.takeWaiting().map { ["bytes": FlutterStandardTypedData(bytes: $0)] })
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// The app was opened with these files.
  func receive(_ files: Set<UIOpenURLContext>) {
    guard let file = files.first(where: \.url.isFileURL) else { return }
    waiting = file
    channel?.invokeMethod("arrive", arguments: nil)
  }

  /// What another app gives is a copy for this one, which nobody else would delete. Never deletes a file of the user. If
  /// it cannot be read, this is empty, and then the app says so.
  private func takeWaiting() -> Data? {
    guard let file = waiting else { return nil }
    waiting = nil
    defer {
      if !file.options.openInPlace { try? FileManager.default.removeItem(at: file.url) }
    }
    return (try? Data(contentsOf: file.url)) ?? Data()
  }

  private static var onClipboard: Data? {
    let clipboard = UIPasteboard.general
    guard clipboard.hasImages else { return nil }
    for type in ["public.png", "public.jpeg", "public.heic"] {
      if let data = clipboard.data(forPasteboardType: type) { return data }
    }
    return clipboard.image?.pngData()
  }

  private static func share(_ png: Data, as name: String, result: FlutterResult) {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    guard let screen = topScreen(), (try? png.write(to: file)) != nil else {
      result(FlutterError(code: "failed", message: "The picture cannot be shared now", details: nil))
      return
    }
    let choice = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    // On an iPad it needs a place to point at.
    choice.popoverPresentationController?.sourceView = screen.view
    choice.popoverPresentationController?.sourceRect = CGRect(
      x: screen.view.bounds.midX, y: screen.view.bounds.midY, width: 0, height: 0)
    choice.popoverPresentationController?.permittedArrowDirections = []
    screen.present(choice, animated: true)
    result(nil)
  }
}

/// Lets the user choose where to save a file. The other side is in lib/storage/files.dart.
class FileSaver: NSObject, UIDocumentPickerDelegate {
  /// The file that the user is choosing a place for, and whom to tell.
  private var unsaved: (file: URL, result: FlutterResult)?

  func listen(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "app.rooklab/files", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "save",
        let arguments = call.arguments as? [String: Any],
        let name = arguments["name"] as? String,
        let bytes = arguments["bytes"] as? FlutterStandardTypedData
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.save(bytes.data, as: name, result: result)
    }
  }

  private func save(_ data: Data, as name: String, result: @escaping FlutterResult) {
    guard unsaved == nil, let screen = topScreen() else {
      result(FlutterError(code: "busy", message: "No file can be chosen now", details: nil))
      return
    }
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = folder.appendingPathComponent(name)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try data.write(to: file)
    } catch {
      result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
      return
    }
    unsaved = (file, result)
    let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    picker.delegate = self
    screen.present(picker, animated: true)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    finish(isSaved: !urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(isSaved: false)
  }

  private func finish(isSaved: Bool) {
    guard let (file, result) = unsaved else { return }
    unsaved = nil
    try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    result(isSaved)
  }
}
