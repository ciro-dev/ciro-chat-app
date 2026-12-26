import Flutter
import UIKit
import AVFAudio
import CallKit
import GoogleMaps
import PushKit
import UserNotifications
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let voipPushes = VoipPushes()

  /// The app has one Flutter engine. It starts at launch, also when iOS starts
  /// the app for a call push while the app is closed: then there is no
  /// scene, but the call needs the app to reach the server.
  private(set) lazy var engine: FlutterEngine = {
    let engine = FlutterEngine(name: "ciro")
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    // 026 kids allowance: the iPhone ⇄ Watch handoff and the actionable
    // notification buttons.
    registerOptionalBridge(named: "WatchSessionBridge", in: engine)
    registerOptionalBridge(named: "NotificationActionBridge", in: engine)
    voipPushes.connect(to: engine.binaryMessenger)
    return engine
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyBBw0N96bf9SGTOf8mCwfHyzPtc7WKYR-A")
    // Always at launch: iOS starts the app for a call push and hands the push
    // over only then.
    voipPushes.start { [unowned self] in _ = self.engine }
    // Not later, in the scene: firebase_messaging asks for the push token when
    // iOS says that the app finished launching, which is before the scene
    // connects. A plugin that registers after that never gets a token.
    _ = engine
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Registers an in-app plugin by class name, i.e. the same as
  /// `XxxBridge.register(with: registry.registrar(forPlugin: "XxxBridge")!)`,
  /// without a compile-time reference. If the bridge file is not in the Runner
  /// target the app still builds and the Dart side sees a missing plugin
  /// (treated as "no watch" / "no action buttons").
  private func registerOptionalBridge(named name: String, in registry: FlutterPluginRegistry) {
    guard let plugin = NSClassFromString(name) as? FlutterPlugin.Type,
          let registrar = registry.registrar(forPlugin: name) else { return }
    plugin.register(with: registrar)
  }

  /// A tap on a notification or one of its action buttons. It is forwarded to
  /// `NotificationActionBridge` as a local event (no direct dependency), then
  /// handled by `super` so firebase_messaging and flutter_local_notifications
  /// still see it.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    NotificationCenter.default.post(
      name: Notification.Name("ciro.notificationActionResponse"),
      object: nil,
      userInfo: [
        "actionIdentifier": response.actionIdentifier,
        "userInfo": response.notification.request.content.userInfo,
      ]
    )
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }
}

/// Shows the Flutter app in the window. The engine can run already, see
/// `AppDelegate.engine`.
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene,
       let app = UIApplication.shared.delegate as? AppDelegate {
      // The window that iOS closed can still hold the engine.
      app.engine.viewController = nil
      let window = UIWindow(windowScene: windowScene)
      window.rootViewController = FlutterViewController(
        engine: app.engine, nibName: nil, bundle: nil)
      self.window = window
      window.makeKeyAndVisible()
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}

// MARK: - Calls while the app is closed

/// Call pushes (PushKit). iOS wants a CallKit call for every one of them,
/// or it closes the app and later stops the pushes. There is no push for the end
/// of a call: Dart hears it from the server, see `call_cubit.dart`.
private class VoipPushes: NSObject, PKPushRegistryDelegate {
  private let registry = PKPushRegistry(queue: .main)
  private var startApp: () -> Void = {}
  private var channel: FlutterMethodChannel?

  /// Calls that are over: a late push for one of them must not ring.
  private var over: [String] = []
  /// Declined, maybe before Dart listened. Dart takes them.
  private var declined: [String] = []

  func start(startApp: @escaping () -> Void) {
    self.startApp = startApp
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
  }

  func connect(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ciro/voip", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "token":
        result(self.registry.pushToken(for: .voIP).map(Self.text(of:)))
      case "takeDeclined":
        result(self.declined)
        self.declined = []
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  func remember(over call: Call, declined: Bool) {
    let id = call.uuid.uuidString.lowercased()
    over = Array((over + [id]).suffix(20))
    if declined { self.declined = Array((self.declined + [id]).suffix(20)) }
  }

  func pushRegistry(
    _ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType
  ) {
    channel?.invokeMethod("token", arguments: Self.text(of: credentials.token))
  }

  func pushRegistry(
    _ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType, completion: @escaping () -> Void
  ) {
    startApp()
    guard let calls = SwiftFlutterCallkitIncomingPlugin.sharedInstance else {
      return completion()
    }
    let push = payload.dictionaryPayload
    func text(_ key: String) -> String { push[key].map { "\($0)" } ?? "" }

    let id = text("callId").lowercased()
    let callerId = text("callerId")
    let isVideo = (push["isVideo"] as? Bool) ?? (text("isVideo") == "true")
    let ringMs = Int(text("ringMs")) ?? 45_000
    let isCall = UUID(uuidString: id) != nil && !callerId.isEmpty
    let name = text("callerName").isEmpty ? callerId : text("callerName")
    let isArabic = UserDefaults.standard.string(forKey: "flutter.locale")?.hasPrefix("ar") ?? false

    // The same values as `buildCallKitParams` and `CallInvite.toExtra` in Dart.
    let data = flutter_callkit_incoming.Data(args: [
      "id": isCall ? id : UUID().uuidString,
      "nameCaller": name.isEmpty ? "Ciro" : name,
      "appName": "Ciro",
      "handle": name,
      "type": isVideo ? 1 : 0,
      "duration": ringMs,
      "extra": [
        "callerId": callerId,
        "callerName": text("callerName"),
        "callerAvatarUrl": text("callerAvatarUrl"),
        "isVideo": isVideo ? "true" : "false",
        "ringUntil": String(Int(Date().timeIntervalSince1970 * 1000) + ringMs),
      ] as NSDictionary,
      "missedCallNotification": [
        "showNotification": true,
        "isShowCallback": false,
        "subtitle": isArabic ? "مكالمة فائتة" : "Missed call",
      ] as [String: Any],
      "ios": [
        "handleType": "generic",
        "supportsVideo": true,
        "maximumCallGroups": 1,
        "maximumCallsPerCallGroup": 1,
        "audioSessionMode": "voiceChat",
        "audioSessionActive": true,
        "supportsDTMF": false,
        "supportsHolding": true,
        "supportsGrouping": false,
        "supportsUngrouping": false,
        "includesCallsInRecents": true,
      ] as [String: Any],
    ])
    let isOver = !isCall || over.contains(id)
    calls.showCallkitIncoming(data, fromPushKit: true) {
      if isOver { calls.endCall(data) }
      completion()
    }
  }

  private static func text(of token: Foundation.Data) -> String {
    token.map { String(format: "%02x", $0) }.joined()
  }
}

/// With this protocol the plugin leaves it to the app to finish each action.
extension AppDelegate: CallkitIncomingAppDelegate {
  func onAccept(_ call: Call, _ action: CXAnswerCallAction) { action.fulfill() }

  func onDecline(_ call: Call, _ action: CXEndCallAction) {
    voipPushes.remember(over: call, declined: true)
    action.fulfill()
  }

  func onEnd(_ call: Call, _ action: CXEndCallAction) {
    voipPushes.remember(over: call, declined: false)
    action.fulfill()
  }

  func onTimeOut(_ call: Call) { voipPushes.remember(over: call, declined: false) }

  func didActivateAudioSession(_ audioSession: AVAudioSession) {}

  func didDeactivateAudioSession(_ audioSession: AVAudioSession) {}

  func providerDidReset() {}
}
