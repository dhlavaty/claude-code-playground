# AGENTS.md: MenuCal

Guide for AI agents and developers working on this repo. It holds the design, the constraints and the implementation plan.

## Goal
MenuCal is a native macOS **menu bar** app that shows a simple **month-view calendar**. It must use as **little CPU and memory as possible**.

Features:
- Shows the current month, with **today highlighted**.
- **Previous / next month** navigation.
- A **Today** button that jumps back to the current month.
- **Week numbers** column.
- The **first day of the week follows the system locale**.
- The menu bar item is a **calendar icon with today's day number**, updated at midnight.
- A right-click menu with **Launch at Login** (toggle) and **Quit**.

## Hard constraints
- **Resource budget:** idle CPU **0.0%**, memory footprint **under ~25 MB**.
- **Pure AppKit. No SwiftUI**, which adds roughly 20–40 MB and extra machinery. No Electron or web views.
- **No timers or polling.** Refresh only on system notifications (see Design).
- **Toolchain:** use only Apple's Command Line Tools, which are already installed (Swift 6.x, `swiftc`, macOS SDK). Don't require Xcode, Homebrew packages or any other tools on the host.
  - Docker is not an option: Linux containers have no AppKit or macOS SDK.
- **No `.xcodeproj`.** The build uses `swiftc` and a Makefile that assembles the `.app` bundle by hand.
- **Deployment target:** macOS 13.0, which `SMAppService` needs.
- **Repo layout rule:** the root holds only `AGENTS.md` and `README.md`. Everything else goes under `app/`: sources, scripts, Makefile and resources. The exceptions are the repo-wide dotfiles `.gitignore` and `.claude/CLAUDE.md` (which imports this file for Claude Code).

## Repository layout
```
macos-calendar/
├── AGENTS.md                         # this file
├── README.md                         # user-facing intro, build & install
├── .gitignore                        # build/, .DS_Store, *.dSYM (repo-wide)
├── .claude/CLAUDE.md                 # "@../AGENTS.md" so Claude Code loads this guide
└── app/
    ├── Makefile
    ├── Resources/Info.plist
    └── Sources/
        ├── main.swift                    # NSApplication bootstrap, .accessory policy
        ├── AppDelegate.swift             # status item, calendar panel, right-click menu, notifications
        ├── CalendarPanel.swift           # borderless panel + rounded opaque background (replaces NSPopover)
        ├── StatusIcon.swift              # renders template NSImage with the day number
        ├── CalendarViewController.swift  # header (month/year, ◀ Today ▶) + grid
        ├── MonthGridView.swift           # custom-drawn weekday header, week numbers, days
        └── LoginItem.swift               # SMAppService.mainApp wrapper
```

## Design decisions (driven by low resource use)
- **Event-driven refresh only.** These observers all call `refreshToday()`:
  - `NSNotification.Name.NSCalendarDayChanged`: fires at midnight and after wake if the day changed.
  - `NSNotification.Name.NSSystemClockDidChange`.
  - `NSWorkspace.didWakeNotification`, observed on the `NSWorkspace.shared.notificationCenter`.
  - `NSLocale.currentLocaleDidChangeNotification`: picks up first-weekday or locale changes.
- **One custom-drawn grid view.** `MonthGridView.draw(_:)` paints every cell. Don't use 42+ `NSTextField`s or a collection view.
- **No `NSPopover`. Use a plain `NSPanel` instead.** This was measured on macOS 26.6:
  - With `NSPopover`, which renders with the glass material, the process held about 47 MB of GPU memory ("Owned physical footprint (graphics)" plus IOSurface) while it was shown. The peak was 75 MB, and memory settled at 24 MB afterwards.
  - With the borderless opaque `CalendarPanel`, the peak is 18 MB and memory settles at 17 MB.
  - Don't reintroduce `NSPopover`, `NSVisualEffectView` or glass materials.
- **Create the panel on open and release it on close.** On close, call `malloc_zone_pressure_relief(nil, 0)` so freed pages go back to the OS. Rebuilding the panel takes a few milliseconds per open.
- **`LSUIElement = true`**, so there is no Dock icon and no main menu. The activation policy is `.accessory`.
- **System colors only** (`labelColor`, `secondaryLabelColor`, `tertiaryLabelColor`, `controlAccentColor`), so dark mode and accent color changes work for free.
- **Build flags:** `-O -wmo`, strip the binary, ad-hoc codesign.

## Components

### `main.swift`
Creates `NSApplication.shared`, sets the `AppDelegate`, calls `setActivationPolicy(.accessory)`, then `app.run()`.

### `AppDelegate`
- `NSStatusItem` with `NSStatusItem.variableLength`. The button image is `StatusIcon.image(day:)`.
- Calls `button.sendAction(on: [.leftMouseUp, .rightMouseUp])` and checks `NSApp.currentEvent?.type`:
  - **Left click** toggles the `CalendarPanel`, which always opens on the current month.
    - The panel is non-activating: it becomes key for keyboard input without activating the app or taking focus from the frontmost app.
    - It is placed centered below the status button and clamped to the screen's `visibleFrame`.
    - It closes on any of these:
      - a click in another app, caught by `NSEvent.addGlobalMonitorForEvents`, which is installed only while the panel is shown;
      - Esc;
      - the panel losing key status (`NSWindow.didResignKeyNotification`), unless the mouse is over our own status item. That click's mouse-up toggles the panel itself; without this check it would close and immediately reopen.
  - **Right click** (or Ctrl+click) shows an `NSMenu`:
    - "Launch at Login", with a checkmark from `LoginItem.isEnabled`.
    - A separator.
    - "Quit MenuCal" (⌘Q).
    - Attach the menu temporarily via `statusItem.menu`, call `button.performClick`, then set the menu back to `nil`, so a left click still opens the calendar.
- Registers the notification observers above.
- `refreshToday()` redraws the status icon and, if the panel is shown, the grid.
- **Debug aid:** `open app/build/MenuCal.app --args -MenuCalDebugCycles 20` opens and closes the panel 20 times, starting 1 s after launch. Use it with `footprint` to measure memory without clicking. Without the argument it does nothing.

### `StatusIcon`
- Draws an 18×18 pt **template** `NSImage`: a rounded-rect calendar outline, a top bar or binding rings, and the day number centered in a bold system font of about 9–10 pt.
- Sets `isTemplate = true`, so the icon adapts to light, dark and tinted menu bars.
- Re-render it only when the day changes.

### `CalendarViewController`
A plain `NSViewController` built in code, with no nib or storyboard.
- **Header row:**
  - A month and year label: `DateFormatter.setLocalizedDateFormatFromTemplate("LLLLyyyy")`.
  - A `◀` button (SF Symbol `chevron.left`), a `Today` button, and a `▶` button (`chevron.right`). Use borderless or recessed styling.
- **State:** `displayedMonth`, the first day of the shown month. For previous and next, call `calendar.date(byAdding: .month, value: ±1, to:)`.
- **Keyboard:** ← and → change the month, `T` jumps to today and Esc closes the panel. The grid view is made first responder in `viewDidAppear` and forwards `keyDown` to the controller.
- **Today button:** disabled while the current month is shown.

### `MonthGridView`
An `NSView` with `isFlipped = true`.
- Uses `Calendar.autoupdatingCurrent`, so `firstWeekday` and week numbering follow the locale.
- **Weekday header:** `shortStandaloneWeekdaySymbols`, rotated by `firstWeekday - 1`. Very short symbols are ambiguous in some locales.
- **Fixed 6-row grid,** so the panel size never changes.
- **Week number column** on the left: `calendar.component(.weekOfYear, from:)`, in a small `secondaryLabelColor` font.
- **Days from adjacent months:** `tertiaryLabelColor`.
- **Days of the shown month:** `labelColor`. Weekend days (`calendar.isDateInWeekend`) are slightly dimmer.
- **Today:** a filled circle in `controlAccentColor` with white text.
- `show(month:)` does all the date math once and caches the cells. `draw(_:)` only paints them.

### `LoginItem`
- `isEnabled`: `SMAppService.mainApp.status == .enabled`.
- `toggle()`: calls `register()` or `unregister()`. On error, show an `NSAlert`.

## Build (`app/Makefile`)
Run all targets from `app/` (`cd app && make …`) or with `make -C app …`.

| Target | What it does |
|---|---|
| `make` / `make build` | Compiles, copies `Resources/Info.plist`, strips the binary, then ad-hoc signs the app. The compile step is `swiftc -O -wmo -target arm64-apple-macos13.0 -framework AppKit -framework ServiceManagement Sources/*.swift -o build/MenuCal.app/Contents/MacOS/MenuCal`. Signing is `codesign --force --sign - build/MenuCal.app`. |
| `make universal` | Builds the arm64 and x86_64 slices and combines them with `lipo`. |
| `make run` | Builds, then runs `open build/MenuCal.app`. |
| `make install` | Copies the app to `~/Applications/MenuCal.app`. The login item needs a stable location. |
| `make clean` | Runs `rm -rf build`. |

`Info.plist` values:

| Key | Value |
|---|---|
| `CFBundleIdentifier` | `local.menucal.MenuCal` |
| `CFBundleName` | `MenuCal` |
| `CFBundleExecutable` | `MenuCal` |
| `CFBundlePackageType` | `APPL` |
| `CFBundleShortVersionString` | `1.0` |
| `CFBundleVersion` | `1` |
| `LSUIElement` | `true` |
| `LSMinimumSystemVersion` | `13.0` |
| `NSHighResolutionCapable` | `true` |

## Verification checklist
1. `make -C app run`: the day-number icon appears in the menu bar and no Dock icon appears.
2. Left click: the current month shows, today is circled and week numbers appear on the left.
3. ◀ and ▶ cross year boundaries correctly (Dec → Jan, Jan → Dec), and the label shows the right year.
   - Today returns to the current month and is disabled while it's shown.
   - The ← → T keys work.
4. Right click: toggle Launch at Login on and off and check System Settings → General → Login Items. Quit works.
5. Locale and first weekday:
   - `open app/build/MenuCal.app --args -AppleLocale en_US` → Sunday first.
   - `-AppleLocale de_DE` → Monday first, ISO weeks.
   - The columns and week numbers shift accordingly.
6. Resources:
   - Check memory with `footprint $(pgrep MenuCal)` or Activity Monitor's "Memory" column. Plain RSS also counts shared memory and overstates usage.
   - Check CPU with `top -pid $(pgrep MenuCal)` for about 30 seconds.
   - The target is under ~25 MB and 0.0% CPU when idle.
   - Run `-MenuCalDebugCycles 20` and confirm memory stays flat and `phys_footprint_peak` stays under ~20 MB.
   - Measured on 2026-11-12 (macOS 26.6.2): 12 MB at launch, 17 MB after the first open (one-time font and symbol caches), 17 MB after 20 cycles, peak 18 MB.
7. Day change: change the system date (or wait for midnight). The icon and highlight should update without a restart.

## Conventions
- Swift 6 language mode. Keep UI code on the main actor (`@MainActor`).
- No third-party dependencies.
- Keep the root clean: only `AGENTS.md` and `README.md` (plus the `.gitignore` and `.claude/` dotfiles). New files go under `app/`.
