import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Another app opens a picture with this one: first when this one was closed, then when it was open.

  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    receive(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    receive(URLContexts)
  }

  private func receive(_ files: Set<UIOpenURLContext>) {
    (UIApplication.shared.delegate as? AppDelegate)?.pictures.receive(files)
  }
}
