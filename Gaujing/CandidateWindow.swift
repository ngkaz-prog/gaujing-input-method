import Cocoa

/// One row in the candidate grid.
struct MenuItem {
    /// The character / punctuation mark to insert when picked.
    let text: String
    /// Small label shown under the character (punctuation name, or the
    /// two-character word for 關聯字). nil for plain code candidates.
    let detail: String?
}

/// The 3x3 candidate grid.
///
/// Layout follows the NUMPAD, not reading order — this is the Q9 spatial
/// mapping and the reason the standalone app exists (Squirrel can only
/// show a vertical list). Numpad keys 7 8 9 are the top row, 4 5 6 the
/// middle, 1 2 3 the bottom:
///
///     7 | 8 | 9
///     4 | 5 | 6
///     1 | 2 | 3
///
/// So the candidate at list index i (0-based) sits at numpad position
/// i+1: index 0 is bottom-left (key 1), index 6 is top-left (key 7).
/// Pressing numpad key k picks list index k-1; clicking a cell picks the
/// same position. The grid always draws all 9 cells (empty ones blank)
/// so positions never shift when a page has fewer than 9 items.
final class CandidateGridView: NSView {
    /// Items for the current page, in list order (index 0 = position 1).
    /// At most 9; fewer is fine (remaining cells stay blank).
    var items: [MenuItem] = [] {
        didSet { needsDisplay = true }
    }
    /// Header text: the composing code (e.g. "313"), or "關聯字" / "標點".
    var title: String = "" {
        didSet { needsDisplay = true }
    }
    /// Current page (0-based) and total pages, shown as "2/5" in the header.
    var page: Int = 0 { didSet { needsDisplay = true } }
    var totalPages: Int = 1 { didSet { needsDisplay = true } }

    /// Called with the numpad position 1...9 when a cell is clicked.
    var onSelect: ((Int) -> Void)?

    // MARK: Layout

    static let cellSize: CGFloat = 52
    static let gap: CGFloat = 4
    static let padding: CGFloat = 10
    static let headerHeight: CGFloat = 28

    static var gridWidth: CGFloat {
        padding * 2 + cellSize * 3 + gap * 2
    }
    static var gridHeight: CGFloat {
        headerHeight + padding * 2 + cellSize * 3 + gap * 2
    }

    /// Grid row (0 = top) and column (0 = left) for list index i.
    /// i=0 -> bottom-left (key 1); i=6 -> top-left (key 7); i=8 -> top-right (key 9).
    static func rowCol(forListIndex i: Int) -> (row: Int, col: Int) {
        ((8 - i) / 3, i % 3)
    }

    /// Numpad position 1...9 for a point in the view, or nil if the point
    /// is not inside a cell.
    func position(at point: NSPoint) -> Int? {
        let gridTop = bounds.height - Self.padding - Self.headerHeight
        for i in 0..<9 {
            let (row, col) = Self.rowCol(forListIndex: i)
            let x = Self.padding + CGFloat(col) * (Self.cellSize + Self.gap)
            let y = gridTop - CGFloat(row + 1) * Self.cellSize - CGFloat(row) * Self.gap
            let cell = NSRect(x: x, y: y, width: Self.cellSize, height: Self.cellSize)
            if cell.contains(point) {
                return i + 1
            }
        }
        return nil
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Rounded background (adapts to Light/Dark Mode via semantic colours).
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        NSColor.controlBackgroundColor.withAlphaComponent(0.96).setFill()
        bg.fill()
        NSColor.separatorColor.setStroke()
        bg.lineWidth = 1
        bg.stroke()

        drawHeader()
        for i in 0..<9 {
            drawCell(listIndex: i)
        }
    }

    private func drawHeader() {
        let headerRect = NSRect(
            x: Self.padding, y: bounds.height - Self.padding - Self.headerHeight,
            width: bounds.width - Self.padding * 2, height: Self.headerHeight
        )
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        (title as NSString).draw(in: headerRect, withAttributes: titleAttrs)

        if totalPages > 1 {
            let pageText = "\(page + 1)/\(totalPages)"
            let pageAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
            let size = (pageText as NSString).size(withAttributes: pageAttrs)
            let rect = NSRect(
                x: headerRect.maxX - size.width, y: headerRect.minY + 2,
                width: size.width, height: size.height
            )
            (pageText as NSString).draw(in: rect, withAttributes: pageAttrs)
        }
    }

    private func drawCell(listIndex i: Int) {
        let (row, col) = Self.rowCol(forListIndex: i)
        let gridTop = bounds.height - Self.padding - Self.headerHeight
        let x = Self.padding + CGFloat(col) * (Self.cellSize + Self.gap)
        let y = gridTop - CGFloat(row + 1) * Self.cellSize - CGFloat(row) * Self.gap
        let cell = NSRect(x: x, y: y, width: Self.cellSize, height: Self.cellSize)

        // Cell background: subtle, slightly raised.
        let path = NSBezierPath(roundedRect: cell.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        NSColor.controlColor.withAlphaComponent(0.55).setFill()
        path.fill()

        // Numpad position number, small, top-left corner.
        let numAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let num = "\(i + 1)"
        (num as NSString).draw(
            in: NSRect(x: cell.minX + 4, y: cell.maxY - 13, width: 12, height: 12),
            withAttributes: numAttrs
        )

        guard i < items.count else { return }
        let item = items[i]

        // The character itself, large and centred.
        let charAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 24),
            .foregroundColor: NSColor.labelColor,
        ]
        let charSize = (item.text as NSString).size(withAttributes: charAttrs)
        let charRect = NSRect(
            x: cell.midX - charSize.width / 2,
            y: cell.midY - charSize.height / 2 + (item.detail == nil ? 0 : 5),
            width: charSize.width, height: charSize.height
        )
        (item.text as NSString).draw(in: charRect, withAttributes: charAttrs)

        // Small detail label under the character (punctuation name / 關聯字 word).
        if let detail = item.detail {
            let detailAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
            let dSize = (detail as NSString).size(withAttributes: detailAttrs)
            let dRect = NSRect(
                x: cell.midX - dSize.width / 2,
                y: cell.minY + 4,
                width: dSize.width, height: dSize.height
            )
            (detail as NSString).draw(in: dRect, withAttributes: detailAttrs)
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let position = position(at: point), position - 1 < items.count {
            onSelect?(position)
        }
    }
}

/// Borderless floating panel that hosts the 3x3 grid. It never activates
/// the app when clicked (nonactivating), so typing focus stays in the
/// client's text field.
final class CandidateWindow: NSPanel {
    private let gridView = CandidateGridView()

    /// Called with the numpad position 1...9 when a cell is clicked.
    var onSelect: ((Int) -> Void)? {
        didSet { gridView.onSelect = onSelect }
    }

    init() {
        let frame = NSRect(
            x: 0, y: 0,
            width: CandidateGridView.gridWidth,
            height: CandidateGridView.gridHeight
        )
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        hasShadow = true
        backgroundColor = .clear
        isOpaque = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary]
        contentView = gridView
    }

    /// Show the grid for the current page.
    /// - Parameters:
    ///   - pageItems: up to 9 items for this page, in list order.
    ///   - title: header text (code, or "關聯字" / "標點").
    ///   - page: current page, 0-based. totalPages: total page count.
    ///   - near: caret line rect in screen coordinates, or nil to fall back
    ///     to the mouse location.
    func show(pageItems: [MenuItem], title: String, page: Int, totalPages: Int, near screenRect: NSRect?) {
        gridView.items = pageItems
        gridView.title = title
        gridView.page = page
        gridView.totalPages = totalPages
        gridView.needsDisplay = true

        let size = NSSize(width: CandidateGridView.gridWidth, height: CandidateGridView.gridHeight)
        var origin: NSPoint
        if let rect = screenRect, let screen = screenContaining(rect) {
            // Below the caret line; above it if there is no room below.
            let visible = screen.visibleFrame
            var below = NSPoint(x: rect.minX, y: rect.minY - size.height - 4)
            if below.y < visible.minY {
                below = NSPoint(x: rect.minX, y: rect.maxY + 4)
            }
            // Clamp horizontally into the visible frame.
            below.x = min(max(below.x, visible.minX), visible.maxX - size.width)
            origin = below
        } else {
            // Fallback: near the mouse pointer.
            let mouse = NSEvent.mouseLocation
            origin = NSPoint(x: mouse.x + 12, y: mouse.y - size.height - 12)
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        orderFront(nil)
    }

    func hide() {
        orderOut(nil)
    }

    private func screenContaining(_ rect: NSRect) -> NSScreen? {
        NSScreen.screens.first { $0.frame.intersects(rect) } ?? NSScreen.main
    }
}
