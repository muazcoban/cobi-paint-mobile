import AVFoundation
import Flutter
import UIKit

/// UIScene life cycle (Info.plist, UIApplicationSceneManifest with
/// FlutterSceneDelegate): required by Apple for apps built with the iOS 27
/// SDK, supported since Flutter 3.38. Plugins register once the implicit
/// engine exists, not in didFinishLaunching.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Small children shake devices; that must not pop up the system Undo alert.
    application.applicationSupportsShakeToEdit = false
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

/// Root view controller (Main.storyboard). While the child colours, iOS
/// defers the system edge gestures: the first swipe from the top or bottom
/// edge only shows the indicator, a second one opens the system UI. HIG,
/// "Going full screen"; Flutter does not offer this itself.
class KidFlutterViewController: FlutterViewController {
  private var defersEdgeGestures = false
  private let wordSpeaker = WordSpeaker()

  override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
    defersEdgeGestures ? [.top, .bottom] : []
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let channel = FlutterMethodChannel(name: "cobi_paint/system_gestures", binaryMessenger: binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "deferEdgeGestures", let shouldDefer = call.arguments as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.defersEdgeGestures = shouldDefer
      self?.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
      result(nil)
    }
    let speech = FlutterMethodChannel(name: "cobi.paint/speech", binaryMessenger: binaryMessenger)
    speech.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.wordSpeaker.handle(call, result: result)
    }
  }
}

/// The word card's English word (lib/services/speech_service.dart), spoken by
/// the system's on-device synthesizer: no network, no recording, nothing
/// stored. It plays through the app's audio session, which the sound effects
/// keep ambient, so the Silent switch silences it like every other sound and
/// it mixes with music instead of stopping it.
final class WordSpeaker {
  private let synthesizer = AVSpeechSynthesizer()

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    let language = arguments?["language"] as? String ?? "en-US"
    switch call.method {
    case "canSpeak":
      result(voice(for: language) != nil)
    case "speak":
      guard let text = arguments?["text"] as? String, !text.isEmpty, let voice = voice(for: language) else {
        result(false)
        return
      }
      synthesizer.stopSpeaking(at: .immediate)
      let utterance = AVSpeechUtterance(string: text)
      utterance.voice = voice
      // A little slower and brighter than the default, for a small child.
      utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.85
      utterance.pitchMultiplier = 1.1
      synthesizer.speak(utterance)
      result(true)
    case "stop":
      synthesizer.stopSpeaking(at: .immediate)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// An installed voice for the language ("en-US"), else one of the same
  /// language from another country ("en-GB").
  private func voice(for language: String) -> AVSpeechSynthesisVoice? {
    if let exact = AVSpeechSynthesisVoice(language: language) {
      return exact
    }
    let base = language.split(separator: "-").first.map(String.init) ?? language
    return AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix(base + "-") }
  }
}
