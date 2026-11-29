import AppKit

/// Borderless floating panel that shows the calendar below the status item.
///
/// Used instead of `NSPopover`: on macOS 26 a popover renders with the glass
/// material, which made the process hold ~40–60 MB of GPU memory while shown.
/// A plain opaque panel needs only a small window backing store.
///
/// It is a non-activating panel: it can become key (for ← → T Esc) without
/// activating the app or taking focus away from the frontmost app.
final class CalendarPanel: NSPanel {
    init(contentViewController controller: NSViewController) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        contentViewController = controller
    }

    override var canBecomeKey: Bool { true }

    /// Sizes the panel to its content and shows it centered below `button`,
    /// kept inside the screen's visible area.
    func show(below button: NSStatusBarButton) {
        guard let buttonWindow = button.window, let contentView else { return }
        let size = contentView.fittingSize
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        var origin = NSPoint(x: buttonRect.midX - size.width / 2, y: buttonRect.minY - size.height - 4)
        if let visible = buttonWindow.screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        }
        setFrame(NSRect(origin: origin, size: size), display: false)
        makeKeyAndOrderFront(nil)
        invalidateShadow()
    }
}

/// Rounded, opaque background for the panel content (system window color,
/// hairline border). Uses `updateLayer`, so it re-resolves colors when the
/// appearance changes between light and dark.
final class PanelBackgroundView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
    }
}
