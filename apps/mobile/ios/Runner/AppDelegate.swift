import Flutter
import AVFoundation
import LocalAuthentication
import PDFKit
import WebKit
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
    case "deviceModel":
      var info = utsname()
      guard uname(&info) == 0 else { result(UIDevice.current.model); return }
      let identifier = withUnsafeBytes(of: &info.machine) { bytes in
        String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
      }
      result(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? identifier)
    case "appearance":
      let style: UIUserInterfaceStyle = (args["dark"] as? Bool ?? false) ? .dark : .light
      for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        for window in scene.windows where window.isKeyWindow { window.overrideUserInterfaceStyle = style }
      }
      result(nil)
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
    case "previewDocument":
      guard let html = args["html"] as? String, let title = args["title"] as? String,
            let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }),
            var presenter = window.rootViewController else { fail("Unable to preview document"); return }
      while let next = presenter.presentedViewController { presenter = next }
      let preview = OrderPDFPreview(html: html, name: title, arabic: args["rtl"] as? Bool == true, result: result)
      let nav = UINavigationController(rootViewController: preview)
      nav.overrideUserInterfaceStyle = (args["dark"] as? Bool ?? false) ? .dark : .light
      nav.modalPresentationStyle = .fullScreen
      presenter.present(nav, animated: true)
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


private final class LandscapeRenderer: UIPrintPageRenderer {
  override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 595.28, height: 841.89) }
  override var printableRect: CGRect { paperRect.insetBy(dx: 30, dy: 28) }
}

private final class OrderPDFPreview: UIViewController, WKNavigationDelegate {
  private let html: String
  private let arabic: Bool
  private let result: FlutterResult
  private let web = WKWebView()
  private let pdf = PDFView()
  private let spinner = UIActivityIndicatorView(style: .medium)
  private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  private var file: URL?
  private var finishing = false

  init(html: String, name: String, arabic: Bool, result: @escaping FlutterResult) {
    self.html = html
    self.arabic = arabic
    self.result = result
    super.init(nibName: nil, bundle: nil)
    title = name
  }
  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    pdf.backgroundColor = .systemBackground
    NotificationCenter.default.addObserver(self, selector: #selector(hidePreview),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
    // Keep the formatting view laid out at the printable width throughout pagination.
    web.frame = LandscapeRenderer().printableRect
    view.addSubview(web)
    pdf.frame = view.bounds
    pdf.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    pdf.autoScales = true
    view.addSubview(pdf)
    spinner.center = view.center
    spinner.autoresizingMask = [.flexibleLeftMargin,.flexibleRightMargin,.flexibleTopMargin,.flexibleBottomMargin]
    view.addSubview(spinner)
    spinner.startAnimating()
    web.navigationDelegate = self
    web.loadHTMLString(html, baseURL: nil)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    webView.callAsyncJavaScript(
      "await Promise.all([document.fonts.load('400 12px Track'), document.fonts.load('600 12px Track')]); await document.fonts.ready; return true",
      arguments: [:],
      in: nil,
      in: .page,
      completionHandler: { [weak self] outcome in
      guard let self = self, self.parent != nil else { return }
      switch outcome {
      case .success: self.render(webView)
      case .failure: self.failed()
      }
      }
    )
  }

  private func render(_ webView: WKWebView) {
    let renderer = LandscapeRenderer()
    renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
    let count = renderer.numberOfPages
    guard count > 0 else { failed(); return }
    renderer.prepare(forDrawingPages: NSRange(location: 0, length: count))
    let data = UIGraphicsPDFRenderer(bounds: renderer.paperRect).pdfData { ctx in
      for i in 0..<count {
        ctx.beginPage()
        renderer.drawPage(at: i, in: renderer.paperRect)
        let page = "\(i + 1) / \(count)" as NSString
        page.draw(at: CGPoint(x: 32, y: renderer.paperRect.height - 21), withAttributes: [.font:UIFont(name: arabic ? "IBMPlexSansArabic" : "IBMPlexSans", size: 9) ?? UIFont.systemFont(ofSize: 9),.foregroundColor: UIColor.black])
      }
    }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let name = (title ?? "BEYOND TRACK").replacingOccurrences(of: "/", with: "-")
      let url = folder.appendingPathComponent(name + ".pdf")
      try data.write(to: url, options: .atomic)
      guard let document = PDFDocument(data: data) else { failed(); return }
      file = url
      pdf.document = document
      pdf.autoScales = true
      spinner.stopAnimating()
      web.removeFromSuperview()
      navigationItem.rightBarButtonItems = [
        UIBarButtonItem(title: arabic ? "مشاركة" : "Share", style: .plain, target: self, action: #selector(share(_:))),
        UIBarButtonItem(title: arabic ? "حفظ" : "Save", style: .plain, target: self, action: #selector(save))]
    } catch { failed() }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
  private func failed() {
    finish(FlutterError(code: "pdf_error", message: arabic ? "تعذر إعداد الملف" : "Unable to prepare PDF", details: nil))
  }
  @objc private func hidePreview() {
    navigationController?.view.isHidden = true
    finish(nil, animated: false)
  }
  private func finish(_ error: FlutterError?, animated: Bool = true) {
    guard !finishing else { return }
    finishing = true
    web.stopLoading()
    guard let presenter = navigationController?.presentingViewController else {
      result(error)
      return
    }
    presenter.dismiss(animated: animated) { self.result(error) }
  }
  @objc private func save() {
    guard let file = file else { return }
    present(UIDocumentPickerViewController(forExporting: [file], asCopy: true), animated: true)
  }
  @objc private func share(_ button: UIBarButtonItem) {
    guard let file = file else { return }
    let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    sheet.popoverPresentationController?.barButtonItem = button
    present(sheet, animated: true)
  }
  @objc private func close() { finish(nil) }
  deinit { try? FileManager.default.removeItem(at: folder) }
}
