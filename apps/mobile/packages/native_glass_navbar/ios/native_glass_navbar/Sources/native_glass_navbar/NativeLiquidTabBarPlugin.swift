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
    let instance = NativeLiquidTabBarPlugin(presentingViewController: registrar.viewController)
    registrar.addMethodCallDelegate(instance, channel: channel)

    let factory = NativeTabBarFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "NativeTabBar")
    registrar.register(NativeGlassControlFactory(messenger: registrar.messenger(), kind: .toggle), withId: "NativeGlassSwitch")
    registrar.register(NativeGlassControlFactory(messenger: registrar.messenger(), kind: .surface), withId: "NativeGlassSurface")
    registrar.register(NativeGlassControlFactory(messenger: registrar.messenger(), kind: .action), withId: "NativeGlassAction")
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

private enum GlassControlKind: Equatable { case toggle, action, surface }

private func glassSurface(neutral: Bool) -> UIVisualEffectView {
  let effect: UIVisualEffect
  if #available(iOS 26.0, *) {
    let glass = UIGlassEffect(style: .regular)
    glass.isInteractive = false
    if !neutral { glass.tintColor = UIColor.systemGreen.withAlphaComponent(0.14) }
    effect = glass
  } else {
    effect = UIBlurEffect(style: .systemThinMaterial)
  }
  let surface = UIVisualEffectView(effect: effect)
  surface.isUserInteractionEnabled = false
  surface.accessibilityElementsHidden = true
  return surface
}

private final class NativeGlassControlFactory: NSObject, FlutterPlatformViewFactory {
  let messenger: FlutterBinaryMessenger
  let kind: GlassControlKind

  init(messenger: FlutterBinaryMessenger, kind: GlassControlKind) {
    self.messenger = messenger
    self.kind = kind
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    NativeGlassControl(frame: frame, id: viewId, args: args, messenger: messenger, kind: kind)
  }
}

private final class AccessibleSwitch: UISwitch {
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    bounds.insetBy(dx: min(0, (bounds.width - 58) / 2),
                   dy: min(0, (bounds.height - 48) / 2)).contains(point)
  }
}

// Keep the system switch's intrinsic aspect ratio even in compact table rows.
private final class SwitchHost: UIView {
  override func layoutSubviews() {
    super.layoutSubviews()
    guard let control = subviews.first as? UISwitch,
          bounds.width > 0, bounds.height > 0 else { return }
    let size = control.intrinsicContentSize
    guard size.width > 0, size.height > 0 else { return }
    let scale = min(1, bounds.width / size.width, bounds.height / size.height)
    control.bounds = CGRect(origin: .zero, size: size)
    control.center = CGPoint(x: bounds.midX, y: bounds.midY)
    control.transform = CGAffineTransform(scaleX: scale, y: scale)
  }
}

private final class NativeGlassControl: NSObject, FlutterPlatformView {
  private let container: UIView
  private let channel: FlutterMethodChannel
  private var toggle: UISwitch?
  private var actionButton: UIButton?

  init(frame: CGRect, id: Int64, args: Any?, messenger: FlutterBinaryMessenger, kind: GlassControlKind) {
    container = kind == .toggle ? SwitchHost(frame: frame) : UIView(frame: frame)
    container.backgroundColor = .clear
    container.overrideUserInterfaceStyle = ((args as? [String: Any])?["dark"] as? Bool ?? false) ? .dark : .light
    channel = FlutterMethodChannel(name: "NativeGlassControl_\(id)", binaryMessenger: messenger)
    super.init()
    if kind == .surface {
      let surface = glassSurface(neutral: (args as? [String: Any])?["neutral"] as? Bool ?? false)
      surface.frame = container.bounds
      surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      container.addSubview(surface)
    } else if kind == .toggle {
      container.clipsToBounds = true
      let control = AccessibleSwitch()
      control.onTintColor = .systemGreen
      control.semanticContentAttribute = (args as? [String: Any])?["rtl"] as? Bool == true ? .forceRightToLeft : .forceLeftToRight
      control.isOn = (args as? [String: Any])?["value"] as? Bool ?? false
      control.isEnabled = (args as? [String: Any])?["enabled"] as? Bool ?? true
      control.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
      container.addSubview(control)
      container.setNeedsLayout()
      toggle = control
    } else {
      let button = UIButton(type: .system)
      var appearance: UIButton.Configuration
      if #available(iOS 26.0, *) {
        appearance = .glass()
      } else {
        appearance = .filled()
        appearance.cornerStyle = .capsule
        let dark = (args as? [String: Any])?["dark"] as? Bool ?? false
        appearance.baseBackgroundColor = UIColor(white: dark ? 48.0/255 : 232.0/255, alpha: 1)
      }
      let options = args as? [String: Any] ?? [:]
      let symbol = options["symbol"] as? String ?? "plus"
      appearance.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
      if symbol == "plus" { appearance.cornerStyle = .capsule }
      let title = options["title"] as? String ?? ""
      appearance.title = title.isEmpty ? nil : title
      appearance.imagePlacement = symbol == "plus" ? .leading : .trailing
      appearance.baseForegroundColor = .label
      button.configuration = appearance
      button.accessibilityLabel = options["accessibilityLabel"] as? String ?? options["title"] as? String ?? symbol
      button.semanticContentAttribute = (options["rtl"] as? Bool ?? false) ? .forceRightToLeft : .forceLeftToRight
      button.isEnabled = options["enabled"] as? Bool ?? true
      button.translatesAutoresizingMaskIntoConstraints = false
      button.addTarget(self, action: #selector(actionPressed), for: .touchUpInside)
      container.addSubview(button)
      NSLayoutConstraint.activate([
        button.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        button.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        button.topAnchor.constraint(equalTo: container.topAnchor),
        button.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      ])
      actionButton = button
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      if call.method == "update", let values = call.arguments as? [String: Any] {
        if let value = values["value"] as? Bool, let toggle = self.toggle, toggle.isOn != value {
          toggle.setOn(value, animated: !UIAccessibility.isReduceMotionEnabled)
        }
        if let rtl = values["rtl"] as? Bool {
          self.toggle?.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        }
        if let enabled = values["enabled"] as? Bool { self.toggle?.isEnabled = enabled }
        if let dark = values["dark"] as? Bool { self.container.overrideUserInterfaceStyle = dark ? .dark : .light }
        if let button = self.actionButton, var appearance = button.configuration {
          if #unavailable(iOS 26.0), let dark = values["dark"] as? Bool {
            appearance.baseBackgroundColor = UIColor(white: dark ? 48.0/255 : 232.0/255, alpha: 1)
          }
          if let title = values["title"] as? String { appearance.title = title.isEmpty ? nil : title }
          if let symbol = values["symbol"] as? String {
            appearance.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
          }
          button.configuration = appearance
        }
        if let rtl = values["rtl"] as? Bool { self.actionButton?.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight }
        if let label = values["accessibilityLabel"] as? String { self.actionButton?.accessibilityLabel = label }
        if let enabled = values["enabled"] as? Bool { self.actionButton?.isEnabled = enabled }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { container }

  @objc private func toggleChanged() {
    channel.invokeMethod("changed", arguments: toggle?.isOn ?? false)
  }

  @objc private func actionPressed() {
    channel.invokeMethod("pressed", arguments: nil)
  }
}
