import UIKit

final class NativeWheelDateSheet: UIViewController, UIAdaptivePresentationControllerDelegate {
	private let localeID: String
	private let initialDate: String
	private let minDate: Date
	private let maxDate: Date
	private let picker = UIDatePicker()
	private let selectedDateLabel = UILabel()
	private let onFinish: (String?) -> Void
	private var didFinish = false

	init(arguments: [String: Any], onFinish: @escaping (String?) -> Void) {
		self.localeID = arguments["locale"] as? String ?? "en"
		self.initialDate = arguments["initialDate"] as? String ?? ""
		self.onFinish = onFinish
		let formatter = Self.isoFormatter
		self.minDate = formatter.date(from: arguments["firstDate"] as? String ?? "1900-01-01") ?? Date(timeIntervalSince1970: 0)
		self.maxDate = formatter.date(from: arguments["lastDate"] as? String ?? "2200-12-31") ?? Date(timeIntervalSince1970: 7_258_118_400)
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .pageSheet
		if arguments["dark"] as? Bool == true {
			overrideUserInterfaceStyle = .dark
		} else {
			overrideUserInterfaceStyle = .light
		}
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

	private static var isoFormatter: DateFormatter {
		let formatter = DateFormatter()
		formatter.locale = Locale(identifier: "en_US_POSIX")
		formatter.calendar = Calendar(identifier: .gregorian)
		formatter.timeZone = .current
		formatter.dateFormat = "yyyy-MM-dd"
		return formatter
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .systemBackground
		configurePicker()
		buildLayout()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		if #available(iOS 15.0, *) {
			let sheet = sheetPresentationController
			sheet?.detents = [.medium(), .large()]
			sheet?.selectedDetentIdentifier = .medium
			sheet?.prefersGrabberVisible = true
			sheet?.prefersScrollingExpandsWhenScrolledToEdge = false
			sheet?.preferredCornerRadius = 28
			presentationController?.delegate = self
		}
	}

	private func configurePicker() {
		picker.datePickerMode = .date
		picker.preferredDatePickerStyle = .wheels
		let displayLocale = Locale(identifier: localeID == "ar" ? "ar-u-nu-latn" : localeID)
		var calendar = Calendar(identifier: .gregorian)
		calendar.locale = displayLocale
		picker.calendar = calendar
		picker.locale = displayLocale
		picker.minimumDate = minDate
		picker.maximumDate = maxDate
		let formatter = Self.isoFormatter
		let proposed = formatter.date(from: initialDate) ?? Date()
		picker.date = min(max(proposed, minDate), maxDate)
		picker.addTarget(self, action: #selector(dateChanged), for: .valueChanged)
		updateSelectedDateLabel()
	}

	private func buildLayout() {
		let cancel = UIButton(type: .system)
		cancel.setTitle(localeID == "ar" ? "إلغاء" : "Cancel", for: .normal)
		cancel.setTitleColor(.secondaryLabel, for: .normal)
		cancel.titleLabel?.font = .systemFont(ofSize: 16, weight: .regular)
		cancel.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

		let done = UIButton(type: .system)
		done.setTitle(localeID == "ar" ? "تم" : "Done", for: .normal)
		done.setTitleColor(UIColor(red: 0.0275, green: 0.3490, blue: 0.9176, alpha: 1), for: .normal)
		done.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
		done.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)

		let toolbar = UIStackView(arrangedSubviews: [cancel, UIView(), done])
		toolbar.axis = .horizontal
		toolbar.alignment = .center
		toolbar.semanticContentAttribute = localeID == "ar" ? .forceRightToLeft : .forceLeftToRight

		selectedDateLabel.font = .systemFont(ofSize: 18, weight: .semibold)
		selectedDateLabel.textColor = .label
		selectedDateLabel.textAlignment = .center

		let confirm = UIButton(type: .system)
		confirm.setTitle(localeID == "ar" ? "اختيار التاريخ" : "Choose date", for: .normal)
		confirm.setTitleColor(.white, for: .normal)
		confirm.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
		confirm.backgroundColor = UIColor(red: 0.0275, green: 0.3490, blue: 0.9176, alpha: 1)
		confirm.layer.cornerRadius = 14
		confirm.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)

		let stack = UIStackView(arrangedSubviews: [toolbar, selectedDateLabel, picker, confirm])
		stack.axis = .vertical
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(stack)
		NSLayoutConstraint.activate([
			stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
			stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
			stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
			stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
			toolbar.heightAnchor.constraint(equalToConstant: 38),
			selectedDateLabel.heightAnchor.constraint(equalToConstant: 30),
			picker.heightAnchor.constraint(equalToConstant: 216),
			confirm.heightAnchor.constraint(equalToConstant: 50),
		])
	}

	@objc private func dateChanged() { updateSelectedDateLabel() }

	private func updateSelectedDateLabel() {
		let formatter = DateFormatter()
		formatter.locale = Locale(identifier: localeID == "ar" ? "ar-u-nu-latn" : localeID)
		formatter.calendar = picker.calendar
		formatter.dateStyle = .full
		formatter.timeStyle = .none
		selectedDateLabel.text = formatter.string(from: picker.date)
	}

	@objc private func cancelTapped() { finish(nil) }
	@objc private func doneTapped() { finish(Self.isoFormatter.string(from: picker.date)) }

	private func finish(_ value: String?) {
		guard !didFinish else { return }
		didFinish = true
		let completion = onFinish
		dismiss(animated: true) { completion(value) }
	}

	func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
		guard !didFinish else { return }
		didFinish = true
		onFinish(nil)
	}
}
