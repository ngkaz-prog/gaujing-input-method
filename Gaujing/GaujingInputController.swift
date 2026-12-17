import Cocoa
import InputMethodKit

/// 九形 input controller (IMKInputController subclass).
///
/// Key routing — the headline feature, possible here because a native IMK
/// app sees RAW key events and can tell numpad keys from top-row keys
/// (Squirrel/Rime cannot split them cleanly; both rows are "the same key"
/// there, which is why the Squirrel version treats them identically):
///
///   NUMPAD = the Chinese channel.
///     digits 1-9 : build the 3-digit code; once the menu is open, pick the
///                  candidate at that 3x3 grid position.
///     digit 0    : next page when a menu is open; with empty input, open
///                  the 標點 (punctuation) picker; while typing a code it
///                  is the 3rd digit (e.g. 440).
///     "." (KP_Decimal) : 關聯字 after a character is committed.
///     Enter (KP_Enter) : commit the first candidate (like Return).
///   TOP ROW = plain numbers, always (the 中英唔使切換 advantage).
///     digits 0-9 : commit the digit itself as a number. Never a code,
///                  never a selection. (With Shift held they are symbols
///                  like # $ % — those pass through untouched.)
///   LETTERS and other keys: pass through untouched (English stays
///     English); an open menu / composing code is cancelled first.
///   Space / Return: commit the first candidate when a menu is open.
///   Esc: cancel the composing code / menu. Backspace: delete a code digit.
///   Left / Right: previous / next candidate page when a menu is open.
///
/// Code format (from the Q9 rules): 獨體 <feature><component>0,
/// 分體 <left feature><component><right feature>; max 3 digits, then pick.
/// Feature digits: 橫7 豎8 撇9 / 點4 折5 圓6 / 十1 交2 缺3; 0 = confirm.
/// Candidates appear only for a complete 3-digit code (like Q9).
@objc(GaujingInputController)
final class GaujingInputController: IMKInputController {

    // MARK: - Menu state

    private enum MenuKind {
        case none
        case candidates   // a 3-digit code -> characters
        case associate    // 關聯字 after a committed character
        case punctuation  // 23 標點 marks
    }

    // Loaded lazily so controller creation itself can never fail or stall
    // on table loading / window creation; each is built on first use.
    private lazy var codeTable = CodeTable()
    private lazy var associateTable = AssociateTable()
    private lazy var userDict = UserDictionary()
    private lazy var candidateWindow = CandidateWindow()

    /// Counts handle() calls for diagnostic logging (first 50 logged).
    private var handleLogCount = 0

    /// Composing code, 0...3 digits. Empty when nothing is being typed.
    private var code = ""
    /// What the open menu shows (full list; the window shows one page).
    private var menuItems: [MenuItem] = []
    /// The code behind a candidates menu (for the learned user dictionary).
    /// nil for associate / punctuation menus.
    private var menuCode: String?
    private var menuKind: MenuKind = .none
    /// Current page, 0-based. 9 items per page.
    private var page = 0
    /// The last character committed (for 關聯字). nil before the first commit.
    private var lastCommittedChar: String?

    private var isMenuOpen: Bool { menuKind != .none }

    // MARK: - macOS virtual keycodes (HIToolbox/Events.h).
    // Numpad and top-row digits have DIFFERENT keycodes — that is what
    // makes the numpad/top-row split possible in a native app.

    private enum Key {
        // Top row (above the letters).
        static let top1: UInt16 = 0x12, top2: UInt16 = 0x13, top3: UInt16 = 0x14
        static let top4: UInt16 = 0x15, top5: UInt16 = 0x17, top6: UInt16 = 0x16
        static let top7: UInt16 = 0x1A, top8: UInt16 = 0x1C, top9: UInt16 = 0x19
        static let top0: UInt16 = 0x1D
        // Numpad (right-hand block).
        static let pad0: UInt16 = 0x52
        static let pad1: UInt16 = 0x53, pad2: UInt16 = 0x54, pad3: UInt16 = 0x55
        static let pad4: UInt16 = 0x56, pad5: UInt16 = 0x57, pad6: UInt16 = 0x58
        static let pad7: UInt16 = 0x59, pad8: UInt16 = 0x5B, pad9: UInt16 = 0x5C
        static let padDecimal: UInt16 = 0x41  // numpad "."
        static let padEnter: UInt16 = 0x4C    // numpad Enter
        // Others.
        static let grave: UInt16 = 0x32       // ` (backtick, top-left)
        static let space: UInt16 = 0x31
        static let `return`: UInt16 = 0x24
        static let escape: UInt16 = 0x35
        static let delete: UInt16 = 0x33      // Backspace
        static let leftArrow: UInt16 = 0x7B
        static let rightArrow: UInt16 = 0x7C

        /// Numpad digit 0...9 for a keycode, or nil.
        static func numpadDigit(for keyCode: UInt16) -> Int? {
            switch keyCode {
            case pad0: return 0
            case pad1: return 1
            case pad2: return 2
            case pad3: return 3
            case pad4: return 4
            case pad5: return 5
            case pad6: return 6
            case pad7: return 7
            case pad8: return 8
            case pad9: return 9
            default: return nil
            }
        }

        /// Top-row digit 0...9 for a keycode, or nil.
        static func topRowDigit(for keyCode: UInt16) -> Int? {
            switch keyCode {
            case top0: return 0
            case top1: return 1
            case top2: return 2
            case top3: return 3
            case top4: return 4
            case top5: return 5
            case top6: return 6
            case top7: return 7
            case top8: return 8
            case top9: return 9
            default: return nil
            }
        }
    }

    // MARK: - Lifecycle

    override init(server: IMKServer, delegate: Any?, client inputClient: Any) {
        super.init(server: server, delegate: delegate, client: inputClient)
        GLog.log("controller init")
    }

    override func activateServer(_ sender: Any) {
        GLog.log("activateServer")
        candidateWindow.onSelect = { [weak self] position in
            self?.pickCandidate(at: position)
        }
    }

    override func deactivateServer(_ sender: Any) {
        GLog.log("deactivateServer")
        candidateWindow.hide()
        code = ""
        menuItems = []
        menuCode = nil
        menuKind = .none
        page = 0
    }

    override func recognizedEvents(_ sender: Any) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    // MARK: - Key dispatch

    override func handle(_ event: NSEvent, client sender: Any) -> Bool {
        let result = handleKey(event, client: sender)
        if handleLogCount < 50 {
            handleLogCount += 1
            GLog.log("handle #\(handleLogCount) keyCode=\(event.keyCode) type=\(event.type.rawValue) -> \(result)")
        }
        return result
    }

    private func handleKey(_ event: NSEvent, client sender: Any) -> Bool {
        guard event.type == .keyDown else { return false }
        // Command / Control / Option shortcuts belong to the app — never eat them.
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) {
            return false
        }
        guard let client = sender as? IMKTextInput else { return false }
        let keyCode = event.keyCode
        let isShift = flags.contains(.shift)

        // Top-row digit with Shift is a symbol (# $ % ^ & * ( ) _) — pass through.
        if isShift, Key.topRowDigit(for: keyCode) != nil {
            cancelComposition(client: client)
            return false
        }

        if let digit = Key.numpadDigit(for: keyCode) {
            return handleNumpadDigit(digit, client: client)
        }
        if let digit = Key.topRowDigit(for: keyCode) {
            return handleTopRowDigit(digit, client: client)
        }
        switch keyCode {
        case Key.padDecimal, Key.grave:
            return handleAssociateTrigger(client: client)
        case Key.space:
            return handleCommitFirst(client: client)
        case Key.return, Key.padEnter:
            return handleCommitFirst(client: client)
        case Key.escape:
            return handleEscape(client: client)
        case Key.delete:
            return handleBackspace(client: client)
        case Key.leftArrow:
            return handlePage(client: client, direction: -1)
        case Key.rightArrow:
            return handlePage(client: client, direction: +1)
        default:
            // Letters and anything else: cancel any open menu / code first,
            // then let the key through (English stays English).
            if isMenuOpen || !code.isEmpty {
                cancelComposition(client: client)
            }
            return false
        }
    }

    // MARK: - Numpad digits (the Chinese channel)

    private func handleNumpadDigit(_ digit: Int, client: IMKTextInput) -> Bool {
        if isMenuOpen {
            if digit == 0 {
                // 0 = next page (Q9 behaviour).
                page = (page + 1) % totalPages
                updateCandidateWindow(client: client)
                return true
            }
            // 1-9 = pick the candidate at that 3x3 grid position.
            pickCandidate(at: digit)
            return true
        }

        if digit == 0 && code.isEmpty {
            // Empty input + 0 = 標點 picker.
            openPunctuation(client: client)
            return true
        }

        if code.count == 3 {
            // A full code with no candidates (invalid code): start fresh
            // with this digit rather than swallowing it silently.
            code = "\(digit)"
            updateMarkedText(client: client)
            return true
        }

        code += "\(digit)"
        if code.count == 3 {
            openCandidates(for: code, client: client)
        } else {
            updateMarkedText(client: client)
        }
        return true
    }

    // MARK: - Top-row digits (plain numbers, always)

    private func handleTopRowDigit(_ digit: Int, client: IMKTextInput) -> Bool {
        // Headline split: the top row NEVER builds a code and NEVER picks
        // a candidate. It commits the digit itself as a number, cancelling
        // any open menu / composing code first.
        cancelComposition(client: client)
        client.insertText("\(digit)", replacementRange: NSRange(location: NSNotFound, length: 0))
        return true
    }

    // MARK: - Menus

    private func openCandidates(for code: String, client: IMKTextInput) {
        let ordered = userDict.ordered(codeTable.candidates(for: code), for: code)
        guard !ordered.isEmpty else {
            // No characters for this code: keep the code as marked text so
            // the user can see it and Backspace; no menu to show.
            updateMarkedText(client: client)
            return
        }
        menuKind = .candidates
        menuCode = code
        menuItems = ordered.map { MenuItem(text: $0.char, detail: nil) }
        page = 0
        updateMarkedText(client: client)
        updateCandidateWindow(client: client)
    }

    private func openPunctuation(client: IMKTextInput) {
        menuKind = .punctuation
        menuCode = nil
        menuItems = punctuationMarks.map { MenuItem(text: $0.mark, detail: $0.name) }
        page = 0
        updateCandidateWindow(client: client)
    }

    private func handleAssociateTrigger(client: IMKTextInput) -> Bool {
        // Only fires with empty input (after a character was committed).
        // While composing, or with a menu open, let the key through.
        guard !isMenuOpen, code.isEmpty else {
            cancelComposition(client: client)
            return false
        }
        guard let last = lastCommittedChar else { return false }
        let related = associateTable.relatedChars(for: last)
        guard !related.isEmpty else { return false }
        menuKind = .associate
        menuCode = nil
        menuItems = related.map { MenuItem(text: $0, detail: last + $0) }
        page = 0
        updateCandidateWindow(client: client)
        return true
    }

    // MARK: - Commit / cancel / paging

    /// Space / Return: commit the first candidate on the current page.
    private func handleCommitFirst(client: IMKTextInput) -> Bool {
        guard isMenuOpen else {
            if !code.isEmpty { cancelComposition(client: client) }
            return false
        }
        pickCandidate(at: 1)
        return true
    }

    private func handleEscape(client: IMKTextInput) -> Bool {
        guard isMenuOpen || !code.isEmpty else { return false }
        cancelComposition(client: client)
        return true
    }

    private func handleBackspace(client: IMKTextInput) -> Bool {
        guard !code.isEmpty else { return false }
        code.removeLast()
        if code.isEmpty {
            // Back to empty: hide any menu, clear marked text.
            menuKind = .none
            menuItems = []
            menuCode = nil
            candidateWindow.hide()
        } else if code.count < 3 {
            // Partial code again: no menu, just marked text.
            menuKind = .none
            menuItems = []
            menuCode = nil
            candidateWindow.hide()
        }
        updateMarkedText(client: client)
        return true
    }

    private func handlePage(client: IMKTextInput, direction: Int) -> Bool {
        guard isMenuOpen, totalPages > 1 else { return false }
        page = (page + direction + totalPages) % totalPages
        updateCandidateWindow(client: client)
        return true
    }

    /// Pick the candidate at 3x3 grid position 1...9 on the current page.
    func pickCandidate(at position: Int) {
        guard isMenuOpen else { return }
        let index = page * 9 + (position - 1)
        guard index >= 0, index < menuItems.count else { return }
        guard let client = self.client() else { return }
        let item = menuItems[index]
        let codeForLearning = menuCode
        commitText(item.text, client: client)
        if let code = codeForLearning {
            userDict.recordSelection(code: code, char: item.text)
        }
    }

    /// Insert text, remember it for 關聯字, and clear all composing state.
    private func commitText(_ text: String, client: IMKTextInput) {
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        lastCommittedChar = text
        code = ""
        menuItems = []
        menuCode = nil
        menuKind = .none
        page = 0
        candidateWindow.hide()
        clearMarkedText(client: client)
    }

    /// Drop the composing code and any open menu without committing.
    private func cancelComposition(client: IMKTextInput) {
        code = ""
        menuItems = []
        menuCode = nil
        menuKind = .none
        page = 0
        candidateWindow.hide()
        clearMarkedText(client: client)
    }

    // MARK: - Window + marked text

    private var totalPages: Int {
        max(1, (menuItems.count + 8) / 9)
    }

    private func pageItems() -> [MenuItem] {
        let start = page * 9
        guard start < menuItems.count else { return [] }
        return Array(menuItems[start..<min(start + 9, menuItems.count)])
    }

    private func menuTitle() -> String {
        switch menuKind {
        case .candidates: return code
        case .associate: return "關聯字" + (lastCommittedChar ?? "")
        case .punctuation: return "標點"
        case .none: return ""
        }
    }

    private func updateCandidateWindow(client: IMKTextInput) {
        guard isMenuOpen else { return }
        candidateWindow.show(
            pageItems: pageItems(),
            title: menuTitle(),
            page: page,
            totalPages: totalPages,
            near: caretScreenRect(for: client)
        )
    }

    /// Show the composing code as marked (preedit) text in the client.
    private func updateMarkedText(client: IMKTextInput) {
        if code.isEmpty {
            clearMarkedText(client: client)
        } else {
            client.setMarkedText(
                code as NSString,
                selectionRange: NSRange(location: code.count, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
        }
    }

    /// Clear any marked (preedit) text. `unmarkText()` is not exposed on
    /// `IMKTextInput` in the macOS 15 SDK, so clear it by setting an empty
    /// marked string instead.
    private func clearMarkedText(client: IMKTextInput) {
        client.setMarkedText(
            "" as NSString,
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
    }

    /// Caret line rect in screen coordinates, or nil if the client cannot
    /// provide one (the window then falls back to the mouse location).
    /// TODO (verify on macOS): firstRect is documented to return screen
    /// coordinates; if the window lands in the wrong place, convert the
    /// lineHeightRectangle through the client's window instead.
    private func caretScreenRect(for client: IMKTextInput) -> NSRect? {
        let selection = client.selectedRange()
        var actual = NSRange(location: NSNotFound, length: 0)
        let rect = client.firstRect(forCharacterRange: selection, actualRange: &actual)
        if rect != .zero { return rect }
        var lineRect = NSRect.zero
        _ = client.attributes(forCharacterIndex: selection.location,
                              lineHeightRectangle: &lineRect)
        if lineRect != .zero { return lineRect }
        return nil
    }
}
