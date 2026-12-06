import Flutter
import UIKit

public class NativeLiquidTabBarPlugin: NSObject, FlutterPlugin {
  private weak var presentingViewController: UIViewController?

  init(presentingViewController: UIViewController?) {
    self.presentingViewController = presentingViewController
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "native_liquid_tab_bar", binaryMessenger: registrar.messenger())
    let instance = NativeLiquidTabBarPlugin(presentingViewController: registrar.viewController())
    registrar.addMethodCallDelegate(instance, channel: channel)

    let factory = NativeTabBarFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "NativeTabBar")
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "showWheelDatePicker", let arguments = call.arguments as? [String: Any] {
      guard let presenter = presentingViewController else {
        result(FlutterError(code: "no_presenter", message: "No iOS view controller is available.", details: nil))
        return
      }
      let sheet = NativeWheelDateSheet(arguments: arguments) { value in
        result(value)
      }
      var top = presenter
      while let presented = top.presentedViewController {
        top = presented
      }
      top.present(sheet, animated: true)
    } else if call.method == "isLiquidGlassSupported" {
      if #available(iOS 26, *) {
        result(true)
      } else {
        result(false)
      }
    } else {
      result(FlutterMethodNotImplemented)
    }
  }
}
