import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterEventChannel(
      name: "openpagelex/reduce_transparency",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setStreamHandler(ReduceTransparencyHandler())
    _ = SystemVoice(messenger: engineBridge.applicationRegistrar.messenger())
    FlutterMethodChannel(
      name: "openpagelex/open_url",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "open", let url = (call.arguments as? String).flatMap(URL.init(string:)) else {
        return result(FlutterMethodNotImplemented)
      }
      UIApplication.shared.open(url) { result($0) }
    }
    FlutterMethodChannel(
      name: "openpagelex/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "keepOn", let isOn = call.arguments as? Bool else {
        return result(FlutterMethodNotImplemented)
      }
      UIApplication.shared.isIdleTimerDisabled = isOn
      result(nil)
    }
    FlutterMethodChannel(
      name: "openpagelex/camera",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "isAvailable" else { return result(FlutterMethodNotImplemented) }
      // The same two checks as in image_picker: a simulator passes only the first one.
      result(
        UIImagePickerController.isSourceTypeAvailable(.camera)
          && UIImagePickerController.isCameraDeviceAvailable(.rear))
    }
  }
}

/// Flutter does not report "Reduce Transparency", so it is sent now and on every change.
class ReduceTransparencyHandler: NSObject, FlutterStreamHandler {
  private var observer: NSObjectProtocol?

  func onListen(withArguments _: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    events(UIAccessibility.isReduceTransparencyEnabled)
    observer = NotificationCenter.default.addObserver(
      forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil, queue: .main
    ) { _ in events(UIAccessibility.isReduceTransparencyEnabled) }
    return nil
  }

  func onCancel(withArguments _: Any?) -> FlutterError? {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    return nil
  }
}
