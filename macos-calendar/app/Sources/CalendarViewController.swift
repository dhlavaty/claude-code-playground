import AppKit

/// Calendar panel content: a header (month + year, ◀ Today ▶) above the month grid.
/// Built in code, without nibs or storyboards.
final class CalendarViewController: NSViewController {
    /// Called when the user presses Esc.
    var onClose: (() -> Void)?

    private let calendar = Calendar.autoupdatingCurrent
    private var displayedMonth = Date()
    private var titleFormatter = DateFormatter()

    private let gridView = MonthGridView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let todayButton = NSButton(title: "Today", target: nil, action: nil)

    // MARK: - Public API

    /// Resets the view to the month containing today.
    func showCurrentMonth() {
        show(month: Date())
    }

    /// Shows the month that contains `date`.
    func show(month date: Date) {
        displayedMonth = calendar.dateInterval(of: .month, for: date)?.start ?? date
        update()
    }

    /// Re-reads locale settings and today's date (called after system changes).
    func refresh() {
        guard isViewLoaded else { return }
        rebuildFormatter()
        update()
    }

    // MARK: - View

    override func loadView() {
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let previous = arrowButton(symbol: "chevron.left", label: "Previous month", action: #selector(showPreviousMonth))
        let next = arrowButton(symbol: "chevron.right", label: "Next month", action: #selector(showNextMonth))

        todayButton.target = self
        todayButton.action = #selector(showToday)
        todayButton.bezelStyle = .rounded
        todayButton.controlSize = .small
        todayButton.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let header = NSStackView(views: [titleLabel, previous, todayButton, next])
        header.orientation = .horizontal
        header.spacing = 2
        // The title (lowest hugging priority) absorbs the spare width, so the
        // ◀ Today ▶ buttons stay pinned to the right edge for every month name.
        header.distribution = .fill

        let root = NSStackView(views: [header, gridView])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 6
        root.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 8, right: 10)
        header.widthAnchor.constraint(equalTo: gridView.widthAnchor).isActive = true

        gridView.keyHandler = { [weak self] event in self?.handleKey(event) ?? false }

        let background = PanelBackgroundView()
        root.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            root.topAnchor.constraint(equalTo: background.topAnchor),
            root.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])

        view = background
        rebuildFormatter()
        update()
        preferredContentSize = background.fittingSize
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // Make the grid receive ← → T Esc key presses.
        view.window?.makeFirstResponder(gridView)
    }

    private func arrowButton(symbol: String, label: String, action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage()
        let button = NSButton(image: image, target: self, action: action)
        button.isBordered = false
        button.toolTip = label
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        return button
    }

    // MARK: - Actions

    @objc private func showPreviousMonth() { step(months: -1) }
    @objc private func showNextMonth() { step(months: 1) }
    @objc private func showToday() { showCurrentMonth() }

    private func step(months: Int) {
        guard let date = calendar.date(byAdding: .month, value: months, to: displayedMonth) else { return }
        displayedMonth = date
        update()
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.specialKey {
        case .leftArrow?:
            step(months: -1)
            return true
        case .rightArrow?:
            step(months: 1)
            return true
        default:
            break
        }
        if event.keyCode == 53 { // Esc
            onClose?()
            return true
        }
        if event.charactersIgnoringModifiers?.lowercased() == "t" {
            showToday()
            return true
        }
        return false
    }

    // MARK: - Rendering

    private func rebuildFormatter() {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("LLLLyyyy")
        titleFormatter = formatter
    }

    private func update() {
        guard isViewLoaded else { return }
        let title = titleFormatter.string(from: displayedMonth)
        // Some locales use lowercase month names ("november 2026"); capitalize the first letter.
        titleLabel.stringValue = title.prefix(1).uppercased(with: titleFormatter.locale) + title.dropFirst()
        gridView.show(month: displayedMonth)
        todayButton.isEnabled = !calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }
}
