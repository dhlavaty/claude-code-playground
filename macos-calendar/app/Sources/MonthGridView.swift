import AppKit

/// Custom-drawn month grid: weekday header, week-number column and a fixed
/// 6 × 7 day grid. All cells are painted in a single `draw(_:)` instead of
/// one view per cell, which keeps memory and layout work minimal.
///
/// Date math runs only in `show(month:)`; `draw(_:)` just paints the cached cells.
final class MonthGridView: NSView {
    /// Handles key presses; returns `true` if the event was consumed.
    var keyHandler: ((NSEvent) -> Bool)?

    private static let cellSize = NSSize(width: 30, height: 24)
    private static let weekColumnWidth: CGFloat = 26
    private static let headerHeight: CGFloat = 20
    private static let rows = 6

    private static let dayFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    private static let todayFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    private static let headerFont = NSFont.systemFont(ofSize: 10, weight: .medium)
    private static let weekFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)

    private struct Cell {
        let day: Int
        let inMonth: Bool
        let isToday: Bool
        let isWeekend: Bool
    }

    private let calendar = Calendar.autoupdatingCurrent
    private var cells: [Cell] = []
    private var weekNumbers: [Int] = []
    private var weekdaySymbols: [String] = []

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(
            width: Self.weekColumnWidth + 7 * Self.cellSize.width,
            height: Self.headerHeight + CGFloat(Self.rows) * Self.cellSize.height
        )
    }

    /// Recomputes the grid for the month containing `month` and redraws.
    func show(month: Date) {
        let cal = calendar
        guard let firstOfMonth = cal.dateInterval(of: .month, for: month)?.start else { return }
        let monthNumber = cal.component(.month, from: firstOfMonth)
        let leadingDays = (cal.component(.weekday, from: firstOfMonth) - cal.firstWeekday + 7) % 7
        guard let gridStart = cal.date(byAdding: .day, value: -leadingDays, to: firstOfMonth) else { return }

        var newCells: [Cell] = []
        newCells.reserveCapacity(7 * Self.rows)
        var newWeeks: [Int] = []
        for index in 0..<(7 * Self.rows) {
            guard let date = cal.date(byAdding: .day, value: index, to: gridStart) else { continue }
            if index % 7 == 0 {
                newWeeks.append(cal.component(.weekOfYear, from: date))
            }
            newCells.append(Cell(
                day: cal.component(.day, from: date),
                inMonth: cal.component(.month, from: date) == monthNumber,
                isToday: cal.isDateInToday(date),
                isWeekend: cal.isDateInWeekend(date)
            ))
        }

        let symbols = cal.shortStandaloneWeekdaySymbols
        weekdaySymbols = (0..<7).map { symbols[(cal.firstWeekday - 1 + $0) % 7] }
        cells = newCells
        weekNumbers = newWeeks
        needsDisplay = true
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let cellWidth = Self.cellSize.width
        let cellHeight = Self.cellSize.height
        let gridX = Self.weekColumnWidth
        let gridY = Self.headerHeight

        // Weekday header (weekend columns dimmer).
        for (column, symbol) in weekdaySymbols.enumerated() {
            let isWeekend = column < cells.count && cells[column].isWeekend
            let rect = NSRect(x: gridX + CGFloat(column) * cellWidth, y: 0, width: cellWidth, height: Self.headerHeight)
            drawCentered(symbol, in: rect, font: Self.headerFont,
                         color: isWeekend ? .tertiaryLabelColor : .secondaryLabelColor)
        }

        // Week numbers + a thin separator next to them.
        for (row, week) in weekNumbers.enumerated() {
            let rect = NSRect(x: 0, y: gridY + CGFloat(row) * cellHeight, width: gridX - 4, height: cellHeight)
            drawCentered(String(week), in: rect, font: Self.weekFont, color: .tertiaryLabelColor)
        }
        NSColor.separatorColor.setFill()
        NSRect(x: gridX - 2, y: gridY + 3, width: 1, height: CGFloat(Self.rows) * cellHeight - 6).fill()

        // Days.
        for (index, cell) in cells.enumerated() {
            let rect = NSRect(
                x: gridX + CGFloat(index % 7) * cellWidth,
                y: gridY + CGFloat(index / 7) * cellHeight,
                width: cellWidth,
                height: cellHeight
            )
            let color: NSColor
            var font = Self.dayFont
            if cell.isToday {
                let diameter = min(cellWidth, cellHeight) - 1
                let circle = NSRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2,
                                    width: diameter, height: diameter)
                NSColor.controlAccentColor.setFill()
                NSBezierPath(ovalIn: circle).fill()
                color = .white
                font = Self.todayFont
            } else if !cell.inMonth {
                color = .tertiaryLabelColor
            } else if cell.isWeekend {
                color = .secondaryLabelColor
            } else {
                color = .labelColor
            }
            drawCentered(String(cell.day), in: rect, font: font, color: color)
        }
    }

    /// Draws `string` centered in `rect`, centering digits by cap height so they
    /// sit visually in the middle (and inside the "today" circle).
    private func drawCentered(_ string: String, in rect: NSRect, font: NSFont, color: NSColor) {
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let width = text.size().width
        // Flipped view: draw(at:) takes the top-left of the line box; the baseline is `ascender` below it.
        let baseline = rect.midY + font.capHeight / 2
        text.draw(at: NSPoint(x: rect.midX - width / 2, y: baseline - font.ascender))
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        if keyHandler?(event) != true {
            super.keyDown(with: event)
        }
    }
}
