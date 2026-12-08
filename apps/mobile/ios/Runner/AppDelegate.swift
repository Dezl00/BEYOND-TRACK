import Flutter
import AVFoundation
import LocalAuthentication
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, AVAudioPlayerDelegate {
  private var notificationPlayer: AVAudioPlayer?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(name: "online.beyondtrack.app/device",
                                       binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(handle)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    func fail(_ message: String) {
      result(FlutterError(code: "device_error", message: message, details: nil))
    }
    func open(_ url: URL?) {
      guard let url = url else { fail("Invalid URL"); return }
      UIApplication.shared.open(url) { opened in
        if opened { result(nil) } else { fail("Unable to open URL") }
      }
    }
    switch call.method {
    case "foregroundTone":
      guard let soundURL = Bundle.main.url(
        forResource: "track_notification",
        withExtension: "wav"
      ) else {
        fail("Notification sound is missing from the app bundle")
        return
      }
      do {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try audioSession.setActive(true)
        notificationPlayer?.stop()
        notificationPlayer = try AVAudioPlayer(contentsOf: soundURL)
        notificationPlayer?.delegate = self
        notificationPlayer?.prepareToPlay()
        notificationPlayer?.play()
        result(nil)
      } catch {
        fail(error.localizedDescription)
      }
    case "unlock":
      LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock BEYOND TRACK") { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "notificationSettings":
      open(URL(string: UIApplication.openSettingsURLString))
    case "openLegalPage":
      guard let page = call.arguments as? String, ["privacy", "terms"].contains(page)
      else { fail("Unknown page"); return }
      open(URL(string: "https://www.beyond-track.online/" + page))
    case "openAttachment":
      guard let raw = args["url"] as? String, let url = URL(string: raw),
            url.scheme == "https", url.host == "res.cloudinary.com"
      else { fail("Invalid attachment URL"); return }
      open(url)
    case "printDocument":
      guard let text = args["text"] as? String else { fail("Missing document"); return }
      let printer = UIPrintInteractionController.shared
      let formatter = UISimpleTextPrintFormatter(text: text)
      formatter.textAlignment = args["rtl"] as? Bool == true ? .right : .left
      printer.printFormatter = formatter
      let info = UIPrintInfo(dictionary: nil)
      info.jobName = args["title"] as? String ?? "BEYOND TRACK"
      printer.printInfo = info
      printer.present(animated: true) { _, _, error in
        if let error = error { fail(error.localizedDescription) } else { result(nil) }
      }
    case "saveFile":
      guard let bytes = args["bytes"] as? FlutterStandardTypedData,
            let name = args["name"] as? String,
            let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }),
            var presenter = window.rootViewController else { fail("Unable to export file"); return }
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let filename = (name as NSString).lastPathComponent
        guard !["", ".", "..", "/"].contains(filename) else { fail("Invalid filename"); return }
        let file = folder.appendingPathComponent(filename)
        try bytes.data.write(to: file)
        while let next = presenter.presentedViewController { presenter = next }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = presenter.view
        share.popoverPresentationController?.sourceRect = presenter.view.bounds
        share.completionWithItemsHandler = { _, _, _, error in
          try? FileManager.default.removeItem(at: folder)
          if let error = error { fail(error.localizedDescription) } else { result(nil) }
        }
        presenter.present(share, animated: true)
      } catch { fail(error.localizedDescription) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === notificationPlayer else { return }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    notificationPlayer = nil
  }
}
