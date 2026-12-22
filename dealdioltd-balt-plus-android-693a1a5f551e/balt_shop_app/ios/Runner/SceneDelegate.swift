import FirebaseAuth
import FirebaseCore
import Flutter
import UIKit

@objc class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    var remainingContexts = Set<UIOpenURLContext>()
    for urlContext in URLContexts {
      if FirebaseApp.app() != nil && Auth.auth().canHandle(urlContext.url) {
        continue
      }
      remainingContexts.insert(urlContext)
    }
    if !remainingContexts.isEmpty {
      super.scene(scene, openURLContexts: remainingContexts)
    }
  }
}
