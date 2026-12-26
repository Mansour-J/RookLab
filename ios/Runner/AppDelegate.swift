import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let fileSaver = FileSaver()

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

  private func topScreen() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var screen = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
    while let next = screen?.presentedViewController { screen = next }
    return screen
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
