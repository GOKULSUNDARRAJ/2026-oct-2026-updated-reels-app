import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioSessionObserversRegistered = false

  @objc private func configurePlaybackAudioSession() {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      try session.setActive(true)
    } catch {
      NSLog("AVAudioSession playback configuration error: \(error.localizedDescription)")
    }
  }

  @objc private func handleAudioSessionInterruption(_ notification: Notification) {
    guard let userInfo = notification.userInfo,
          let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    if type == .ended {
      configurePlaybackAudioSession()
    }
  }

  private func registerAudioSessionObservers() {
    guard !audioSessionObserversRegistered else { return }
    audioSessionObserversRegistered = true
    let center = NotificationCenter.default
    center.addObserver(
      self,
      selector: #selector(configurePlaybackAudioSession),
      name: UIScene.didActivateNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(configurePlaybackAudioSession),
      name: UIScene.willEnterForegroundNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(configurePlaybackAudioSession),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(handleAudioSessionInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(configurePlaybackAudioSession),
      name: AVAudioSession.mediaServicesWereResetNotification,
      object: nil
    )
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    configurePlaybackAudioSession()
    registerAudioSessionObservers()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    configurePlaybackAudioSession()
    super.applicationDidBecomeActive(application)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BaltAudioSessionChannel") {
      let channel = FlutterMethodChannel(
        name: "com.balt.audio_session",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "ensurePlayback" {
          self?.configurePlaybackAudioSession()
          result(true)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
