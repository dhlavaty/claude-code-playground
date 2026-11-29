import AppKit
import Darwin

/// Owns the status item, the calendar panel and the right-click menu.
///
/// Resource notes:
/// - No timers. The UI is refreshed only from system notifications (day change,
///   clock/time zone change, wake, locale change), so idle CPU is 0%.
/// - The calendar panel and its views exist only while it is shown. On close
///   they are released and freed malloc pages are returned to the system, so
///   the idle footprint stays at the launch baseline.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: CalendarPanel?            // non-nil only while shown
    private var outsideClickMonitor: Any?        // installed only while shown
    private var panelObservers: [NSObjectProtocol] = []
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        updateStatusIcon()
        observeSystemChanges()
        runDebugCyclesIfRequested()
    }

    /// Measurement aid: `open MenuCal.app --args -MenuCalDebugCycles 20` opens and
    /// closes the calendar 20 times, so memory can be checked with `footprint`
    /// without clicking. Does nothing unless the argument is passed.
    private func runDebugCyclesIfRequested() {
        let cycles = UserDefaults.standard.integer(forKey: "MenuCalDebugCycles")
        guard cycles > 0 else { return }
        Task { @MainActor [weak self] in
            // Give the menu bar time to place the status item first.
            try? await Task.sleep(for: .seconds(1))
            for _ in 0..<cycles {
                self?.showCalendar()
                try? await Task.sleep(for: .milliseconds(400))
                self?.closeCalendar()
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    // MARK: - Status item

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if wantsMenu {
            closeCalendar()
            showMenu()
        } else if panel != nil {
            closeCalendar()
        } else {
            showCalendar()
        }
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let now = Date()
        let day = Calendar.autoupdatingCurrent.component(.day, from: now)
        let fullDate = DateFormatter.localizedString(from: now, dateStyle: .full, timeStyle: .none)
        let image = StatusIcon.image(day: day)
        image.accessibilityDescription = fullDate
        button.image = image
        button.toolTip = fullDate
    }

    // MARK: - Calendar panel

    private func showCalendar() {
        guard panel == nil, let button = statusItem.button else { return }

        let controller = CalendarViewController()
        controller.onClose = { [weak self] in self?.closeCalendar() }
        controller.showCurrentMonth()

        let panel = CalendarPanel(contentViewController: controller)
        self.panel = panel
        panel.show(below: button)
        button.highlight(true)

        // Global monitors only see events delivered to *other* apps, so clicks on
        // our own status item still reach `statusItemClicked` and toggle normally.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeCalendar() }
        }

        // Close when another window takes focus (e.g. Cmd-Tab to another app),
        // but not when the click that caused it is on our own status item:
        // that click's mouse-up toggles the panel itself.
        panelObservers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isMouseOverStatusItem() else { return }
                self.closeCalendar()
            }
        })
    }

    private func closeCalendar() {
        guard let panel else { return }
        self.panel = nil

        for observer in panelObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        panelObservers.removeAll()
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        statusItem.button?.highlight(false)

        panel.orderOut(nil)
        panel.contentViewController = nil

        // After the panel and its views are deallocated, hand freed malloc pages
        // back to the OS so the idle footprint returns to its baseline.
        Task { @MainActor in
            _ = malloc_zone_pressure_relief(nil, 0)
        }
    }

    private func isMouseOverStatusItem() -> Bool {
        guard let button = statusItem.button, let window = button.window else { return false }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        return rect.contains(NSEvent.mouseLocation)
    }

    // MARK: - Right-click menu

    private func showMenu() {
        let menu = NSMenu()

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit MenuCal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        // Attach temporarily so the menu gets native positioning and highlighting,
        // then detach so a left click keeps opening the calendar.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.toggle()
    }

    // MARK: - System change notifications

    private func observeSystemChanges() {
        let center = NotificationCenter.default
        let refreshNames: [Notification.Name] = [
            .NSCalendarDayChanged,                       // midnight, and after wake if the day changed
            .NSSystemClockDidChange,
            .NSSystemTimeZoneDidChange,
            NSLocale.currentLocaleDidChangeNotification, // first weekday, region, language
        ]
        for name in refreshNames {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshToday() }
            })
        }

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshToday() }
        })
    }

    private func refreshToday() {
        updateStatusIcon()
        (panel?.contentViewController as? CalendarViewController)?.refresh()
    }
}
