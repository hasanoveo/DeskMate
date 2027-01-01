import AI
import AppKit
import Quartz
import Core
import DesignSystem
import SwiftUI

/// A plain-text editor that shows Markdown as formatted text (DESIGN.md §4, plan 013): marks
/// are hidden on every line but the ones the cursor is on, where they show, dimmed. Boxes can
/// be checked, lists go on with Return, links open with ⌘-click. The text is never changed by
/// the way it is shown — the binding always holds plain Markdown (D-049).
struct MarkdownEditor: View {
    @Binding var text: String
    /// VoiceOver name of the field.
    let accessibilityLabel: String
    /// Changes when the editor should take the keyboard.
    var focusRequest: Int = 0
    /// The editor got (`true`) or lost (`false`) the keyboard.
    var onFocusChange: (Bool) -> Void = { _ in }
    /// Escape was pressed; `nil` leaves Escape to the system.
    var onEscape: (() -> Void)?
    /// Lets the screen open "Edit with AI" on this editor (⌘J, ⌘K).
    var handle: MarkdownEditorHandle?
    /// What "Edit with AI" needs from the screen; `nil` leaves the editor without it.
    var aiEdit: MarkdownAIEdit?
    /// What links to notes in the text need from the screen (plan 023); `nil` leaves them plain.
    var noteLinks: MarkdownNoteLinks?
    /// Keeps the lines at a length that reads well (plan 018): in a wide pane the text is a
    /// centered column of `columnWidth`. A note's text does; a task's notes fill their field.
    var limitsLineLength = false
    /// Where the text was being read, and where to keep it (plan 019): a note's text has one.
    var readingPlace: MarkdownReadingPlaceKeeper?
    /// The text came to have headings (`true`) or lost its last one (plan 019).
    var onHeadingsChange: (Bool) -> Void = { _ in }

    /// How far the text view insets its text from its left edge; a placeholder follows it.
    static let textInset = MarkdownTextEditor.textInset

    /// The widest the text column of an editor that limits its line length gets; what stands
    /// under such an editor lines up with it.
    @MainActor static var columnWidth: CGFloat {
        (Layout.Editor.measure * Typography.Editor.body.pointSize).rounded() + 2 * textInset
    }

    /// What is under the cursor, for the menus (a box for ⌘↩, a link for "Open Link").
    @State private var cursor: MarkdownCursor?
    /// Runs Edit → Find… on this editor's text (plan 018).
    @State private var finder = MarkdownFinder()
    /// The keyboard is in the text or in its find bar: ⌘F and ⌘G search this text.
    @State private var canFind = false

    var body: some View {
        MarkdownTextEditor(
            text: $text,
            accessibilityLabel: accessibilityLabel,
            focusRequest: focusRequest,
            onFocusChange: onFocusChange,
            onEscape: onEscape,
            handle: handle,
            aiEdit: aiEdit,
            noteLinks: noteLinks,
            limitsLineLength: limitsLineLength,
            readingPlace: readingPlace,
            onHeadingsChange: onHeadingsChange,
            finder: finder,
            onCursorChange: { cursor = $0 },
            onFindAvailabilityChange: { canFind = $0 }
        )
        .focusedSceneValue(\.markdownCursor, cursor)
        .focusedSceneValue(\.markdownFinder, canFind ? finder : nil)
    }
}

/// Where a text was being read (plan 019): the first character of the line at the top of the
/// view, and the cursor. UTF-16 offsets.
struct MarkdownReadingPlace: Equatable {
    var top: Int
    var cursor: Int?
}

/// Loads where a text was being read and keeps where it is being read now.
@MainActor
final class MarkdownReadingPlaceKeeper {
    let load: () -> MarkdownReadingPlace?
    let keep: (MarkdownReadingPlace) -> Void

    init(load: @escaping () -> MarkdownReadingPlace?, keep: @escaping (MarkdownReadingPlace) -> Void) {
        self.load = load
        self.keep = keep
    }
}

/// Searches the text of a Markdown editor with the system's find bar (plan 018): Edit → Find…
/// (⌘F), Find Next (⌘G) and Find Previous (⇧⌘G) while the keyboard is in the text or in the bar.
@MainActor
final class MarkdownFinder {
    fileprivate weak var coordinator: MarkdownTextEditor.Coordinator?

    func perform(_ action: NSTextFinder.Action) {
        coordinator?.find(action)
    }
}

/// What the cursor of a Markdown editor is on, while the editor has the keyboard.
struct MarkdownCursor: Equatable {
    /// The line is a checklist item: ⌘↩ checks its box.
    var isOnCheckbox = false
    /// The cursor is in a link that may be opened.
    var link: URL?
}

/// The `NSTextView` behind `MarkdownEditor` (D-049): styling is applied to the text storage,
/// which leaves the selection and the field's own undo alone. TextKit 1, so hidden marks can
/// be left out of the layout glyph by glyph (plan 013, step 1).
struct MarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    /// VoiceOver name of the field.
    let accessibilityLabel: String
    /// Changes when the editor should take the keyboard.
    var focusRequest: Int = 0
    /// The editor got (`true`) or lost (`false`) the keyboard.
    var onFocusChange: (Bool) -> Void = { _ in }
    /// Escape was pressed; `nil` leaves Escape to the system.
    var onEscape: (() -> Void)?
    /// Lets the screen open "Edit with AI" on this editor (⌘J, ⌘K).
    var handle: MarkdownEditorHandle?
    /// What "Edit with AI" needs from the screen; `nil` leaves the editor without it.
    var aiEdit: MarkdownAIEdit?
    /// What links to notes in the text need from the screen (plan 023).
    var noteLinks: MarkdownNoteLinks?
    /// The text is a centered column of at most `MarkdownEditor.columnWidth` (plan 018).
    var limitsLineLength = false
    /// Where the text was being read, and where to keep it (plan 019).
    var readingPlace: MarkdownReadingPlaceKeeper?
    /// The text came to have headings or lost its last one (plan 019).
    var onHeadingsChange: (Bool) -> Void = { _ in }
    /// Lets the Edit menu search this editor's text (plan 018).
    var finder: MarkdownFinder?
    /// What the cursor is on changed (`nil` when the editor does not have the keyboard).
    var onCursorChange: (MarkdownCursor?) -> Void = { _ in }
    /// The keyboard came into the text or its find bar (`true`) or left both (`false`).
    var onFindAvailabilityChange: (Bool) -> Void = { _ in }

    /// How far the text view insets its text from its left edge (the line fragment padding);
    /// a placeholder drawn over the editor follows it.
    static let textInset = Spacing.xs

    /// Up to this length (UTF-16 units) the text goes to the binding on every key; a longer one
    /// only after a pause in typing, or at once when the screen asks for it (plan 019): copying
    /// and comparing a book on every key is what made typing in it slow.
    static let immediateTextLimit = 20_000
    /// The pause after which a long text goes to the binding.
    static let textPause: TimeInterval = 0.3

    /// How long after the last key press the screen stores the text (plan 019): a moment for a
    /// usual text; a longer pause for a book, whose search index is written again on each save.
    static func savePause(for text: String) -> Duration {
        text.utf16.count > 100_000 ? .seconds(2) : .milliseconds(400)
    }

    /// Posted when the editors' text size changed (Settings → General, plan 018): open editors
    /// style their text again.
    static let typographyDidChange = Notification.Name("MarkdownTypographyDidChange")

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        // TextKit 1: the layout manager leaves hidden marks out glyph by glyph (T1).
        let storage = NSTextStorage()
        let layoutManager = MarkdownLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        let textView = MarkdownTextView(frame: .zero, textContainer: container)
        textView.coordinator = context.coordinator
        textView.delegate = context.coordinator
        textView.textStorage?.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        // The system's find bar, above the text; matches show while the search is typed (plan 018).
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = .zero
        textView.limitsLineLength = limitsLineLength
        textView.textContainer?.lineFragmentPadding = Self.textInset
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.typingAttributes = MarkdownAttributes.base(scale: Typography.Editor.scale)
        textView.setAccessibilityLabel(accessibilityLabel)
        // Read and styled once, as the text goes in (plan 019).
        textView.string = text
        textView.displaysLinkToolTips = false
        context.coordinator.observeEmbeds()
        scrollView.documentView = textView
        // Where the text is being read is kept when scrolling stops (plan 019).
        scrollView.contentView.postsBoundsChangedNotifications = true
        context.coordinator.observeScrolling(of: scrollView.contentView)
        context.coordinator.textView = textView
        context.coordinator.lastText = text
        context.coordinator.lastFocusRequest = focusRequest
        handle?.coordinator = context.coordinator
        finder?.coordinator = context.coordinator
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        handle?.coordinator = coordinator
        finder?.coordinator = coordinator
        guard let textView = coordinator.textView else { return }
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.limitsLineLength = limitsLineLength
        // Compared with what the editor last gave or got, not with the text view: a long text is
        // not handed over on every key (plan 019), and comparing a book on every update is slow.
        if text != coordinator.lastText, !textView.hasMarkedText() {
            // The text changed elsewhere (undo, redo): show it and forget the field's own
            // undo steps, which no longer fit the text.
            coordinator.replaceText(with: text, in: textView)
        }
        if coordinator.lastFocusRequest != focusRequest {
            coordinator.lastFocusRequest = focusRequest
            // After this update: taking the keyboard reports back to the view, and a view
            // cannot change its state while it is being updated.
            DispatchQueue.main.async { [weak textView, weak coordinator] in
                guard let textView, textView.window?.firstResponder !== textView else { return }
                coordinator?.restorePlaceIfNeeded()
                textView.window?.makeFirstResponder(textView)
                // Asked for from the keyboard (a new note, Return in the list): writing goes on where
                // it was left (plan 019) — at the end of the text when nothing was kept.
                let length = (textView.string as NSString).length
                if let place = coordinator?.parent.readingPlace?.load() {
                    let cursor = min(max(place.cursor ?? place.top, 0), length)
                    textView.setSelectedRange(NSRange(location: cursor, length: 0))
                } else {
                    let end = NSRange(location: length, length: 0)
                    textView.setSelectedRange(end)
                    textView.scrollRangeToVisible(end)
                }
            }
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        // Leaving the text (another note, a narrow window): where it was being read is kept.
        coordinator.keepPlace()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate, @preconcurrency NSTextStorageDelegate {
        var parent: MarkdownTextEditor
        weak var textView: MarkdownTextView?
        var lastFocusRequest = 0
        /// The field's own undo steps: typing is undone here while the cursor is in the text.
        let typingUndo = UndoManager()
        private var isReplacingText = false
        /// The text the binding has from this editor, or the one it last showed from the binding.
        var lastText = ""
        /// Hands a long text to the binding once typing pauses.
        private var pendingText: DispatchWorkItem?
        /// The text as last read: styles, marks, links (plan 013).
        private(set) var document = MarkdownDocument("")
        /// The lines shown as written; `nil` while the editor does not have the keyboard.
        private var openLines: Range<Int>?
        private var lastCursor: MarkdownCursor?

        init(_ parent: MarkdownTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isReplacingText, let textView else { return }
            // The find bar's "Replace" changes the text while the keyboard is in the bar (plan
            // 018): the screen's editing path runs once around it, as for a checked box, so the
            // change is stored and is one step of the window's undo — not also one of the field's.
            let isOutside = textView.window?.firstResponder !== textView
            if isOutside {
                parent.onFocusChange(true)
                flushText(force: true)
                parent.onFocusChange(false)
                typingUndo.removeAllActions()
            } else if (textView.string as NSString).length <= MarkdownTextEditor.immediateTextLimit {
                flushText(force: true)
            } else {
                // A long text: only after a pause, or when the screen asks (plan 019).
                pendingText?.cancel()
                let work = DispatchWorkItem { [weak self] in self?.flushText() }
                pendingText = work
                DispatchQueue.main.asyncAfter(deadline: .now() + MarkdownTextEditor.textPause, execute: work)
            }
        }

        /// Whether the editor has typing the binding does not have yet.
        var hasPendingText: Bool { pendingText != nil }

        /// Gives the binding the text as it is in the editor, when it has not got it yet (or with
        /// `force`, after a change).
        func flushText(force: Bool = false) {
            guard force || pendingText != nil, let textView else { return }
            pendingText?.cancel()
            pendingText = nil
            let length = (textView.string as NSString).length
            // From the document, which holds the text already: a Swift string, quick to compare.
            let current = document.length == length ? String(decoding: document.units, as: UTF16.self) : textView.string
            guard current != lastText else { return }
            lastText = current
            parent.text = current
        }

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard editedMask.contains(.editedCharacters) else { return }
            // Typed text moves the characters after it: the top is wherever the view is.
            anchor = nil
            // Only the lines the change touches are read and styled again (plan 019): a note may be
            // a whole book. The change was `old` in the text before it.
            let old = editedRange.location..<(NSMaxRange(editedRange) - delta)
            var changed: Range<Int>
            let storageText = textStorage.string as NSString
            if document.length == storageText.length - delta, old.lowerBound >= 0, old.upperBound <= document.length {
                var inserted = [UInt16](repeating: 0, count: editedRange.length)
                storageText.getCharacters(&inserted, range: editedRange)
                changed = document.replace(old, with: inserted)
            } else {
                document = MarkdownDocument(units: Self.units(of: storageText))
                changed = 0..<document.length
            }
            // The line being typed in stays open; the selection settles right after (T3). Lines that
            // were open elsewhere close: they are styled again too.
            var regions = [changed]
            if let textView, textView.window?.firstResponder === textView {
                if let previous = openLines.flatMap({ Self.moved($0, by: old, delta: delta) }) { regions.append(previous) }
                let edited = editedRange.location..<NSMaxRange(editedRange)
                openLines = document.openLines(for: edited)
            } else if openLines != nil {
                // The keyboard is elsewhere (the find bar's Replace): every line is closed.
                if let previous = openLines.flatMap({ Self.moved($0, by: old, delta: delta) }) { regions.append(previous) }
                openLines = nil
            }
            for region in regions {
                MarkdownAttributes.apply(
                    to: textStorage, document: document, open: openLines, region: region, embedWidth: embedWidth, inEditor: true
                )
            }
            reportHeadings()
        }

        private var hadHeadings = false

        /// Tells the screen when the text came to have headings or lost its last one.
        private func reportHeadings() {
            let has = document.headingCount > 0
            guard has != hadHeadings else { return }
            hadHeadings = has
            // After this change: the screen's state cannot change while views are being updated.
            DispatchQueue.main.async { [weak self] in self?.parent.onHeadingsChange(has) }
        }

        // MARK: Headings (plan 019)

        /// The text's headings, in order.
        func headings() -> [MarkdownHeading] {
            MarkdownHeadings.headings(in: document)
        }

        /// The heading the text being read comes under.
        func currentHeading(in headings: [MarkdownHeading]) -> Int? {
            MarkdownHeadings.current(in: headings, at: currentTop() ?? 0)
        }

        /// Brings a heading to the top of the view; with `placingCursor`, the cursor goes to the
        /// end of its line (the line then shows as written, D-126).
        func go(to heading: MarkdownHeading, placingCursor: Bool) {
            guard let textView, heading.line.upperBound <= (textView.string as NSString).length else { return }
            if placingCursor { textView.setSelectedRange(NSRange(location: heading.line.upperBound, length: 0)) }
            scrollToLine(at: heading.line.lowerBound)
            keepPlace()
        }

        /// Where a range of the text before a change is after it; `nil` when the change touches it
        /// (then it is among the lines read again).
        private static func moved(_ range: Range<Int>, by change: Range<Int>, delta: Int) -> Range<Int>? {
            if range.upperBound < change.lowerBound { return range }
            if range.lowerBound > change.upperBound { return (range.lowerBound + delta)..<(range.upperBound + delta) }
            return nil
        }

        /// The units of a string from the text storage, read at once.
        static func units(of string: NSString) -> [UInt16] {
            var units = [UInt16](repeating: 0, count: string.length)
            string.getCharacters(&units, range: NSRange(location: 0, length: string.length))
            return units
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            placeChanged()
            // After the text view has finished moving: a change of layout in the middle of a move
            // makes the arrow keys land a line too far.
            guard !isOpenLinesUpdateScheduled else { return }
            isOpenLinesUpdateScheduled = true
            DispatchQueue.main.async { [weak self] in
                self?.isOpenLinesUpdateScheduled = false
                self?.updateOpenLines()
            }
        }

        private var isOpenLinesUpdateScheduled = false

        /// Opens the lines the selection touches and closes the others (T3, T5): only the lines
        /// that change are styled again. Not while the mouse is still selecting, nor while text
        /// is being composed.
        func updateOpenLines() {
            guard let textView, let storage = textView.textStorage else { return }
            let isFocused = textView.window?.firstResponder === textView
            if textView.isTrackingMouse || textView.hasMarkedText() { return }
            let selected = textView.selectedRange()
            // A selected image stays an image (plan 020): its line is not opened.
            let new = isFocused && textView.selectedImageRange == nil
                ? document.openLines(for: selected.location..<NSMaxRange(selected)) : nil
            reportCursor(isFocused ? selected : nil)
            guard new != openLines, document.length == storage.length else { return }
            let old = openLines
            openLines = new
            let regions = [old, new].compactMap { $0 }
            storage.beginEditing()
            for region in regions {
                MarkdownAttributes.apply(
                    to: storage, document: document, open: new, region: region, embedWidth: embedWidth, inEditor: true
                )
            }
            storage.endEditing()
            // Lay the changed lines out now: the next arrow key must move over the text as it is
            // shown, not as it was before the line opened.
            if let layoutManager = textView.layoutManager {
                for region in regions {
                    let lines = document.lineRange(containing: region.lowerBound).lowerBound..<document.lineRange(containing: region.upperBound).upperBound
                    layoutManager.ensureLayout(forCharacterRange: NSRange(location: lines.lowerBound, length: lines.count))
                }
            }
        }

        private func reportCursor(_ selection: NSRange?) {
            var cursor: MarkdownCursor?
            if let selection {
                let offset = selection.location
                let link = document.link(at: offset, includingEnd: true)
                cursor = MarkdownCursor(
                    isOnCheckbox: MarkdownEdit.checkbox(in: document, onLineAt: offset) != nil,
                    link: link?.openableOrAttachmentURL
                )
            }
            guard cursor != lastCursor else { return }
            lastCursor = cursor
            // After this update: the screen's state cannot change while views are being updated.
            DispatchQueue.main.async { [weak self] in self?.parent.onCursorChange(cursor) }
        }

        // MARK: Boxes and links

        /// Flips the box at `box` (plan 013, T7, T8). With the keyboard in the editor it is an
        /// edit of the field (its ⌘Z takes it back); otherwise the screen's editing path runs once,
        /// so the change is stored and is one step of the window's undo.
        func toggleCheckbox(_ box: Range<Int>) {
            guard let textView, let change = MarkdownEdit.toggleCheckbox(in: document, box: box) else { return }
            if textView.window?.firstResponder === textView {
                // The cursor stays where it is: one character inside the box changes, the length does not.
                let selection = textView.selectedRange()
                textView.apply(change)
                textView.setSelectedRange(selection)
            } else {
                var units = document.length == (textView.string as NSString).length
                    ? document.units : Self.units(of: textView.string as NSString)
                units.replaceSubrange(change.range, with: Array(change.replacement.utf16))
                parent.onFocusChange(true)
                flushText()
                parent.text = String(decoding: units, as: UTF16.self)
                parent.onFocusChange(false)
            }
        }

        /// The box at a character, on any line.
        func checkbox(at index: Int) -> Range<Int>? {
            document.checkbox(at: index)
        }

        /// The link at a character that may be opened: a web address, or an attachment (plan 016).
        func openableLink(at index: Int) -> URL? {
            document.link(at: index)?.openableOrAttachmentURL
        }

        /// Whether the line of a character shows its Markdown as written: the cursor is on it (D-126).
        func isLineOpen(at index: Int) -> Bool {
            guard let openLines else { return false }
            return openLines.lowerBound <= index && index <= openLines.upperBound
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            typingUndo
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
            // Esc closes Quick Look first (plan 020).
            if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
                QLPreviewPanel.shared().orderOut(nil)
                return true
            }
            guard let onEscape = parent.onEscape else { return false }
            onEscape()
            return true
        }

        func restyle(_ textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            // The document follows every change of the text; it is read again only if it did not.
            if document.length != storage.length { document = MarkdownDocument(units: Self.units(of: storage.string as NSString)) }
            storage.beginEditing()
            MarkdownAttributes.apply(to: storage, document: document, open: openLines, embedWidth: embedWidth, inEditor: true)
            storage.endEditing()
        }

        // MARK: Where the text is being read (plan 019)

        private(set) var didRestorePlace = false
        private var pendingPlace: DispatchWorkItem?
        /// The character the editor put at the top itself (restored, or kept through a change of
        /// width or text size): it stays the reading place until the user scrolls or types, so the
        /// text settling into its width does not move it.
        private var anchor: Int?
        private var isScrollingItself = false
        /// When the width last changed: the scroll view moves by itself for a moment after it.
        private var widthChangedAt = Date.distantPast
        private var scrollObserver: NSObjectProtocol?
        private var quitObserver: NSObjectProtocol?

        /// Keeps where the text is being read a moment after scrolling stops, and on quitting.
        func observeScrolling(of clipView: NSClipView) {
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: clipView, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // The user scrolled: the place is wherever the view is now. Not while a new width
                    // settles, when the view moves by itself.
                    if !self.isScrollingItself, Date.now.timeIntervalSince(self.widthChangedAt) > 0.5 { self.anchor = nil }
                    self.placeChanged()
                }
            }
            quitObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.keepPlace() }
            }
        }

        /// The view scrolled or the cursor moved: kept once it settles.
        func placeChanged() {
            guard didRestorePlace, parent.readingPlace != nil else { return }
            pendingPlace?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.keepPlace() }
            pendingPlace = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        }

        /// Keeps where the text is being read now.
        func keepPlace() {
            pendingPlace?.cancel()
            pendingPlace = nil
            guard didRestorePlace, let keeper = parent.readingPlace, let textView, let top = currentTop() else { return }
            let isFocused = textView.window?.firstResponder === textView
            // Without the keyboard the cursor stays where it was left.
            let cursor = isFocused ? textView.selectedRange().location : keeper.load()?.cursor
            keeper.keep(MarkdownReadingPlace(top: top, cursor: cursor))
        }

        /// Shows the text from where it was being read, once the editor is in a window and has its
        /// width. Only once: afterwards the view is the user's.
        func restorePlaceIfNeeded() {
            guard !didRestorePlace, let textView, textView.window != nil, textView.bounds.width > 1 else { return }
            didRestorePlace = true
            guard let place = parent.readingPlace?.load() else { return }
            let length = (textView.string as NSString).length
            if let cursor = place.cursor {
                textView.setSelectedRange(NSRange(location: min(max(cursor, 0), length), length: 0))
            }
            scrollToLine(at: min(max(place.top, 0), length))
        }

        /// The reading place's character: the one the editor put at the top, or the top line's first.
        func currentTop() -> Int? {
            anchor ?? topCharacter()
        }

        /// The text view's width is about to change: the line at the top stays there (plan 019).
        func widthWillChange() -> Int? {
            widthChangedAt = .now
            return didRestorePlace ? currentTop() : nil
        }

        /// The first character of the line at the top of the view.
        func topCharacter() -> Int? {
            guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return nil }
            let length = (textView.string as NSString).length
            guard length > 0 else { return 0 }
            let visible = textView.visibleRect
            let point = NSPoint(x: container.lineFragmentPadding + 1, y: max(visible.minY - textView.textContainerOrigin.y, 0) + 1)
            let glyph = layoutManager.glyphIndex(for: point, in: container)
            var fragment = NSRange()
            layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &fragment)
            return min(layoutManager.characterIndexForGlyph(at: fragment.location), length)
        }

        /// Scrolls so that the line with `character` is at the top of the view.
        func scrollToLine(at character: Int) {
            guard let textView, let layoutManager = textView.layoutManager else { return }
            let length = (textView.string as NSString).length
            guard length > 0 else { return }
            let index = min(character, length - 1)
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: 0, length: index + 1))
            let glyph = layoutManager.glyphIndexForCharacter(at: index)
            let rect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            // A screen below the line too: the view is only as tall as what is laid out, and a view
            // that ends at this line cannot scroll it to the top.
            if let container = textView.textContainer {
                let below = NSRect(x: 0, y: rect.minY, width: container.size.width, height: textView.visibleRect.height + rect.height)
                layoutManager.ensureLayout(forBoundingRect: below, in: container)
                textView.sizeToFit()
            }
            anchor = index
            isScrollingItself = true
            textView.scroll(NSPoint(x: 0, y: max(rect.minY + textView.textContainerOrigin.y, 0)))
            isScrollingItself = false
        }

        // MARK: Find (plan 018)

        private var responderObservation: NSKeyValueObservation?
        private var canFind = false

        /// Runs a find command on the text: shows the find bar, or goes to the next or previous match.
        func find(_ action: NSTextFinder.Action) {
            guard let textView else { return }
            let sender = NSMenuItem()
            sender.tag = action.rawValue
            textView.performTextFinderAction(sender)
        }

        /// Follows the keyboard in the editor's window: find commands are for this text while the
        /// keyboard is in it or in its find bar, which is a part of the editor's scroll view.
        func windowChanged(to window: NSWindow?) {
            responderObservation = window?.observe(\.firstResponder, options: [.initial, .new]) { [weak self] _, _ in
                // After the change is complete; the screen's state is not changed during an update.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.updateFindAvailability() }
                }
            }
            if window == nil { updateFindAvailability() }
        }

        private func updateFindAvailability() {
            var available = false
            if let textView, let scrollView = textView.enclosingScrollView,
               let responder = textView.window?.firstResponder as? NSView {
                available = responder === textView || responder.isDescendant(of: scrollView)
            }
            guard available != canFind else { return }
            canFind = available
            parent.onFindAvailabilityChange(available)
        }

        // MARK: Images, files and link cards (plan 016)

        /// The width an image or a card may take: the text's width. `nil` before the editor is laid out.
        var embedWidth: CGFloat? {
            guard let container = textView?.textContainer else { return nil }
            let width = container.size.width - 2 * container.lineFragmentPadding
            return width > 1 ? width : nil
        }

        private var lastEmbedWidth: CGFloat?
        private var embedObserver: NSObjectProtocol?

        private var typographyObserver: NSObjectProtocol?

        /// Draws images and previews again when one has arrived, and the whole text when its size
        /// was changed in Settings (plan 018).
        func observeEmbeds() {
            guard embedObserver == nil else { return }
            embedObserver = NotificationCenter.default.addObserver(forName: NoteEmbeds.didLoad, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let textView = self.textView else { return }
                    self.restyle(textView)
                }
            }
            typographyObserver = NotificationCenter.default.addObserver(
                forName: MarkdownTextEditor.typographyDidChange, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let textView = self.textView else { return }
                    textView.typingAttributes = MarkdownAttributes.base(scale: Typography.Editor.scale)
                    // The same line stays at the top while the text gets larger or smaller (plan 019).
                    let top = self.currentTop()
                    // The column is as wide as the text is large; images follow it.
                    textView.updateColumn()
                    self.restyle(textView)
                    if let top { self.scrollToLine(at: top) }
                }
            }
        }

        /// The editor got wider or narrower: images take the new width.
        func widthChanged() {
            guard let textView, let width = embedWidth, abs(width - (lastEmbedWidth ?? 0)) > 0.5 else { return }
            lastEmbedWidth = width
            guard !MarkdownEmbeds.embeds(in: document, lines: 0..<(document.length + 1)).isEmpty else { return }
            restyle(textView)
        }

        /// Inserts the files of a pasteboard, each on its own line; tells the user about files that
        /// are too large. Returns whether anything was handled.
        func insertAttachments(from pasteboard: NSPasteboard, in textView: NSTextView) -> Bool {
            guard NoteEmbeds.shared.isAvailable else { return false }
            let added = NoteEmbeds.shared.add(from: pasteboard)
            if !added.lines.isEmpty {
                let selected = textView.selectedRange()
                let text = textView.string as NSString
                var insertion = added.lines.joined(separator: "\n")
                if selected.location > 0, text.character(at: selected.location - 1) != 0x0A { insertion = "\n" + insertion }
                let end = NSMaxRange(selected)
                if end < text.length, text.character(at: end) != 0x0A { insertion += "\n" }
                textView.insertText(insertion, replacementRange: selected)
            }
            if !added.tooLarge.isEmpty, let window = textView.window {
                let alert = NSAlert()
                alert.messageText = added.tooLarge.count == 1
                    ? String(localized: "“\(added.tooLarge[0])” is larger than 25 MB.")
                    : String(localized: "These files are larger than 25 MB: \(added.tooLarge.joined(separator: ", ")).")
                alert.beginSheetModal(for: window)
            }
            return !added.lines.isEmpty || !added.tooLarge.isEmpty
        }

        /// The image or card drawn at a character, if any.
        func embed(at index: Int) -> MarkdownEmbedBox? {
            guard let storage = textView?.textStorage, index < storage.length else { return nil }
            return storage.attribute(.markdownEmbed, at: index, effectiveRange: nil) as? MarkdownEmbedBox
        }

        func replaceText(with text: String, in textView: NSTextView) {
            isReplacingText = true
            defer { isReplacingText = false }
            pendingText?.cancel()
            pendingText = nil
            lastText = text
            let selection = textView.selectedRange()
            textView.string = text
            let length = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
            typingUndo.removeAllActions()
        }

        func focusChanged(_ focused: Bool) {
            // What was typed becomes one step of the window's undo once the field is left: the
            // binding gets it first.
            if !focused {
                flushText()
                typingUndo.removeAllActions()
                keepPlace()
            }
            parent.onFocusChange(focused)
            // After the responder change is complete, so the editor knows whether it has the keyboard.
            DispatchQueue.main.async { [weak self] in self?.updateOpenLines() }
        }

        // MARK: Edit with AI

        private var aiPopover: NSPopover?
        private var aiRun: TextEditRun?

        /// Opens "Edit with AI" on the selection — on the whole text when nothing is selected or
        /// the cursor is not in the editor. `initialAction` runs at once instead of the list.
        func showAIEdit(initialAction: TextEditAction? = nil) {
            guard let textView, let aiEdit = parent.aiEdit, aiPopover == nil else { return }
            let whole = textView.string as NSString
            guard (whole as String).contains(where: { !$0.isWhitespace }) else { return }
            let isFocused = textView.window?.firstResponder === textView
            var range = NSRange(location: 0, length: whole.length)
            var scope = AIEditContext.Scope.wholeText
            let selected = textView.selectedRange()
            if isFocused, selected.length > 0,
               whole.substring(with: selected).contains(where: { !$0.isWhitespace }) {
                range = selected
                scope = .selection
            }
            let original = whole.substring(with: range)
            let context = AIEditContext(
                text: original,
                scope: scope,
                titleSource: whole as String,
                titleScope: aiEdit.titleScope,
                titleIsInserted: aiEdit.onTitle == nil,
                initialAction: initialAction
            )
            let service = aiEdit.service
            let run = TextEditRun { () throws(AIError) -> any AIProvider in try service.provider() }
            let popover = NSPopover()
            popover.behavior = .transient
            popover.delegate = self
            popover.contentViewController = NSHostingController(rootView: AIEditPopover(
                context: context,
                ai: service,
                run: run,
                onAccept: { [weak self] action, proposal in
                    self?.accept(proposal, for: action, replacing: original, in: range) ?? false
                },
                onOpenSettings: aiEdit.openSettings,
                onClose: { [weak popover] in popover?.close() }
            ).environment(\.locale, aiEdit.locale))
            aiPopover = popover
            aiRun = run
            // Under the last line of what is edited, so the original stays in view above the proposal.
            popover.show(relativeTo: anchorRect(for: range, in: textView), of: textView, preferredEdge: .maxY)
        }

        /// Takes an accepted proposal: checks that the text it was made for is still there, closes
        /// the popover and puts the proposal into the text. `false` when the text has changed.
        private func accept(_ proposal: String, for action: TextEditAction, replacing original: String, in range: NSRange) -> Bool {
            guard let textView else { return false }
            if action != .suggestTitle {
                let current = textView.string as NSString
                guard NSMaxRange(range) <= current.length, current.substring(with: range) == original else { return false }
            }
            aiPopover?.close()
            // After this turn of the run loop: closing the popover moves the keyboard and updates
            // views, and a change of view state made during that update would be dropped.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if action == .suggestTitle, let onTitle = parent.aiEdit?.onTitle {
                    onTitle(proposal)
                } else if action == .suggestTitle {
                    // A note's title is its first line: the suggestion becomes a new first line.
                    replace(NSRange(location: 0, length: 0), with: proposal + "\n\n", selecting: proposal)
                } else {
                    replace(range, with: proposal, selecting: proposal)
                }
            }
            return true
        }

        /// Replaces through the text view's own editing, so ⌘Z in the field takes it back.
        private func replace(_ range: NSRange, with replacement: String, selecting selected: String) {
            guard let textView, NSMaxRange(range) <= (textView.string as NSString).length else { return }
            if textView.window?.firstResponder !== textView {
                textView.window?.makeFirstResponder(textView)
            }
            guard textView.shouldChangeText(in: range, replacementString: replacement) else { return }
            textView.textStorage?.replaceCharacters(in: range, with: replacement)
            textView.didChangeText()
            let inserted = NSRange(location: range.location, length: (selected as NSString).length)
            textView.setSelectedRange(inserted)
            textView.scrollRangeToVisible(inserted)
        }

        // MARK: Links to notes (plan 023)

        private var noteLinkPopover: NSPopover?

        /// Shows the picker of notes at `range`; the picked note's link replaces that range. With
        /// `keepsText` the text in the range becomes the link's text (a selection); otherwise the
        /// note's title does (the typed "[[").
        func showNoteLinkPicker(replacing range: NSRange, keepsText: Bool) {
            guard let textView, let links = parent.noteLinks, noteLinkPopover == nil, aiPopover == nil else { return }
            let original = (textView.string as NSString).substring(with: range)
            let popover = NSPopover()
            popover.behavior = .transient
            popover.delegate = self
            let insert: (UUID) -> Void = { [weak self] id in self?.insertNoteLink(to: id, replacing: range, original: original, keepsText: keepsText) }
            popover.contentViewController = NSHostingController(rootView: PickerPopover(
                mode: .single,
                prompt: Text("Find or create a note"),
                options: links.options(),
                chosen: [],
                cleanName: { name in
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                },
                onPick: { id in if let id { insert(id) } },
                onCreate: { name in if let id = links.create(name) { insert(id) } },
                onClose: { [weak popover] in popover?.close() },
                emptyText: Text("No notes")
            ).environment(\.locale, links.locale))
            noteLinkPopover = popover
            // After this turn of the run loop: "[[" opens it from inside a key press, and the
            // text view finishes handling that key first.
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView, self.noteLinkPopover === popover else { return }
                popover.show(relativeTo: self.anchorRect(for: range, in: textView), of: textView, preferredEdge: .maxY)
            }
        }

        /// Puts the link into the text — unless the text there has changed meanwhile — and tells
        /// the screen, which links the two items.
        private func insertNoteLink(to id: UUID, replacing range: NSRange, original: String, keepsText: Bool) {
            guard let textView, let links = parent.noteLinks else { return }
            let text = textView.string as NSString
            guard NSMaxRange(range) <= text.length, text.substring(with: range) == original else { return }
            var fallback: LocalizedStringResource = "New Note"
            fallback.locale = links.locale
            let title = links.title(id) ?? ""
            let markdown = NoteReference.markdown(
                text: keepsText && !original.isEmpty ? original : title, id: id, fallback: String(localized: fallback)
            )
            textView.window?.makeFirstResponder(textView)
            textView.insertText(markdown, replacementRange: range)
            links.linked(id)
        }

        /// A link to a note shows the note's title as it is now, not its address.
        func textView(_ textView: NSTextView, willDisplayToolTip tooltip: String, forCharacterAt characterIndex: Int) -> String? {
            guard let id = NoteReference.id(fromTarget: tooltip) else { return tooltip }
            if let title = parent.noteLinks?.title(id) { return title }
            var missing: LocalizedStringResource = "Note not found"
            missing.locale = parent.noteLinks?.locale ?? .current
            return String(localized: missing)
        }

        /// Where the popover points: the last line of what is edited — or, when that line is
        /// scrolled out of view, the nearest edge of the visible text.
        private func anchorRect(for range: NSRange, in textView: NSTextView) -> NSRect {
            let visible = textView.visibleRect
            let probe = NSRange(location: max(NSMaxRange(range) - 1, 0), length: min(range.length, 1))
            let onScreen = textView.firstRect(forCharacterRange: probe, actualRange: nil)
            var rect = NSRect(x: visible.minX + MarkdownTextEditor.textInset, y: visible.maxY - 1, width: 1, height: 1)
            if let window = textView.window, onScreen != .zero {
                let line = textView.convert(window.convertFromScreen(onScreen), from: nil)
                if visible.intersects(line.insetBy(dx: -1, dy: -1)) {
                    rect = line
                } else if line.maxY <= visible.minY {
                    rect.origin.y = visible.minY
                }
            }
            rect.size.width = max(rect.width, 1)
            return rect
        }
    }
}

extension MarkdownTextEditor.Coordinator: NSPopoverDelegate {
    func popoverDidClose(_ notification: Notification) {
        if let closed = notification.object as? NSPopover, closed === noteLinkPopover {
            noteLinkPopover = nil
            return
        }
        // Closing — by Escape, a click elsewhere or an accepted proposal — ends the request.
        aiRun?.cancel()
        aiRun = nil
        aiPopover = nil
    }
}

/// Lets the screen that shows a `MarkdownEditor` open "Edit with AI" on it, and take its text.
@MainActor
final class MarkdownEditorHandle {
    fileprivate(set) weak var coordinator: MarkdownTextEditor.Coordinator?

    func editWithAI(_ initialAction: TextEditAction? = nil) {
        coordinator?.showAIEdit(initialAction: initialAction)
    }

    /// Gives the binding what was typed and not handed over yet (a long text is handed over only
    /// after a pause, plan 019). Call before reading the bound text to store or share it.
    func flushText() {
        coordinator?.flushText()
    }

    /// Whether the editor has typing the binding does not have yet.
    var hasPendingText: Bool {
        coordinator?.hasPendingText ?? false
    }

    /// The text's headings and the one being read (plan 019).
    func headings() -> (all: [MarkdownHeading], current: Int?) {
        guard let coordinator else { return ([], nil) }
        let all = coordinator.headings()
        return (all, coordinator.currentHeading(in: all))
    }

    /// Brings a heading to the top of the text; the cursor goes there when the text had the keyboard.
    func go(to heading: MarkdownHeading, placingCursor: Bool) {
        coordinator?.go(to: heading, placingCursor: placingCursor)
    }

    /// Whether this editor's text view is `responder`.
    func isText(_ responder: NSResponder?) -> Bool {
        responder != nil && responder === coordinator?.textView
    }
}

/// What "Edit with AI" needs from the screen an editor is on.
struct MarkdownAIEdit {
    let service: AIService
    /// The context menu item, in the interface language.
    let menuTitle: String
    let locale: Locale
    /// What a title suggestion is made from, by name: a task's notes or a note's whole text.
    let titleScope: AIEditContext.Scope
    /// Takes a suggested title (a task's); `nil` adds it to the text as a new first line (a note's).
    let onTitle: ((String) -> Void)?
    let openSettings: () -> Void
}

/// What a text's links to notes need from the screen that shows it (plan 023, C): which notes
/// there are, how to go to one, and what to do once a link has been put into the text.
struct MarkdownNoteLinks {
    let locale: Locale
    /// The notes a link may point to, most recently changed first.
    let options: () -> [PickerPopover.Option]
    /// A note's title as it is now; `nil` when the note is gone.
    let title: (UUID) -> String?
    /// Goes to a note.
    let open: (UUID) -> Void
    /// A link to this note was put into the text: the screen links the two items.
    let linked: (UUID) -> Void
    /// Makes a note that starts with this line, linked already; `nil` when it could not be made.
    let create: (String) -> UUID?
}

/// The text view of `MarkdownEditor`: reports when it gets and loses the keyboard, and handles
/// what the preview adds — boxes, links, Return and Tab in lists (plan 013).
final class MarkdownTextView: NSTextView {
    weak var coordinator: MarkdownTextEditor.Coordinator?
    /// The mouse is selecting: open lines wait until it is released (T3).
    private(set) var isTrackingMouse = false
    /// The text is a centered column no wider than `MarkdownEditor.columnWidth` (plan 018).
    var limitsLineLength = false {
        didSet { if limitsLineLength != oldValue { updateColumn() } }
    }

    /// Insets the text on both sides by what the view is wider than the column: the lines keep a
    /// length that reads well and the scroller stays at the edge of the pane.
    func updateColumn() {
        let spare = limitsLineLength ? bounds.width - MarkdownEditor.columnWidth : 0
        let inset = NSSize(width: max(0, (spare / 2).rounded(.down)), height: 0)
        if textContainerInset != inset { textContainerInset = inset }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        coordinator?.windowChanged(to: window)
        // After this layout pass, when the view has its width (plan 019).
        DispatchQueue.main.async { [weak self] in self?.coordinator?.restorePlaceIfNeeded() }
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became {
            coordinator?.focusChanged(true)
            DispatchQueue.main.async { [weak self] in self?.updateImageRing() }
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            coordinator?.focusChanged(false)
            DispatchQueue.main.async { [weak self] in self?.updateImageRing() }
        }
        return resigned
    }

    /// A click on a box checks it, and a click on a link or a card opens it, without taking the
    /// keyboard (T8, plan 020).
    override var acceptsFirstResponder: Bool {
        if let event = NSApp.currentEvent, event.type == .leftMouseDown, event.window === window {
            switch clickTarget(atWindowPoint: event.locationInWindow) {
            case .checkbox?, .link?, .webEmbed?: return false
            case .image?, nil: break
            }
        }
        return super.acceptsFirstResponder
    }

    /// The editor's document when it holds the text as shown (always, but while text is composed):
    /// the edits of the keys and menus read it instead of copying the whole text (plan 019).
    private var document: MarkdownDocument? {
        guard let document = coordinator?.document, document.length == (string as NSString).length else { return nil }
        return document
    }

    /// Applies an edit through the text view's own editing, so the field's undo takes it back.
    func apply(_ change: MarkdownEdit.Change) {
        let range = NSRange(location: change.range.lowerBound, length: change.range.count)
        guard NSMaxRange(range) <= (string as NSString).length else { return }
        if change.range.isEmpty, change.replacement.isEmpty {
            setSelectedRange(NSRange(location: change.selection.lowerBound, length: change.selection.count))
            return
        }
        guard shouldChangeText(in: range, replacementString: change.replacement) else { return }
        textStorage?.replaceCharacters(in: range, with: change.replacement)
        didChangeText()
        setSelectedRange(NSRange(location: change.selection.lowerBound, length: change.selection.count))
        scrollRangeToVisible(selectedRange())
    }

    // MARK: Mouse

    /// What a plain click at a point is for (plan 020); `nil` where it puts the cursor.
    enum ClickTarget {
        /// A checklist box: the click checks it (plan 013).
        case checkbox(Range<Int>)
        /// A link on a line that does not show its Markdown: the click opens it.
        case link(URL)
        /// A link's card, or an image at a web address: the click opens the address.
        case webEmbed(MarkdownEmbedBox)
        /// An image of the note: the click selects it.
        case image(MarkdownEmbedBox, NSRange)
    }

    func clickTarget(atWindowPoint location: NSPoint) -> ClickTarget? {
        if let index = characterIndex(atWindowPoint: location) {
            if let box = coordinator?.checkbox(at: index) { return .checkbox(box) }
            if let url = coordinator?.openableLink(at: index), coordinator?.isLineOpen(at: index) == false { return .link(url) }
        }
        guard let (box, range) = embed(atWindowPoint: location) else { return nil }
        return box.address == nil ? .image(box, range) : .webEmbed(box)
    }

    /// The character whose drawn glyph is under the event; `nil` over empty space.
    private func characterIndex(under event: NSEvent) -> Int? {
        characterIndex(atWindowPoint: event.locationInWindow)
    }

    override func mouseDown(with event: NSEvent) {
        let target = clickTarget(atWindowPoint: event.locationInWindow)
        if case let .checkbox(box)? = target {
            coordinator?.toggleCheckbox(box)
            return
        }
        // ⌘-click opens a link on any line, and an image or a card (plan 013, 016).
        if event.modifierFlags.contains(.command) {
            if let index = characterIndex(under: event), let url = coordinator?.openableLink(at: index) {
                open(url)
                return
            }
            if let (box, _) = embed(atWindowPoint: event.locationInWindow) {
                box.open()
                return
            }
        }
        if event.modifierFlags.contains(.control), target != nil {
            rightMouseDown(with: event)
            return
        }
        let isPlain = event.modifierFlags.isDisjoint(with: [.command, .shift, .option, .control])
        switch target {
        case let .link(url)? where isPlain:
            // A click opens the link when the button is released; a drag selects the text as usual.
            guard event.clickCount == 1 else { return }
            if followsClick(from: event) {
                open(url)
                return
            }
            window?.makeFirstResponder(self)
        case let .webEmbed(box)? where isPlain:
            if event.clickCount == 1, followsClick(from: event) { box.open() }
            return
        case let .image(box, range)? where isPlain:
            // A click selects the image, a double click shows it in Quick Look.
            selectImage(range)
            if event.clickCount == 2, case let .image(_, id?) = box.content { showQuickLook(id) }
            return
        default:
            break
        }
        isTrackingMouse = true
        super.mouseDown(with: event)
        isTrackingMouse = false
        coordinator?.updateOpenLines()
    }

    /// A right click (or a Control-click) on a link, a card or an image shows its menu without
    /// moving the cursor there: the line keeps showing the link, card or image (plan 020).
    override func rightMouseDown(with event: NSEvent) {
        let target = clickTarget(atWindowPoint: event.locationInWindow)
        if case let .image(_, range)? = target { selectImage(range) }
        switch target {
        case .link?, .webEmbed?, .image?:
            if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
        case .checkbox?, nil:
            super.rightMouseDown(with: event)
        }
    }

    /// Waits for the button to be released: `true` for a click, `false` once the pointer has
    /// moved more than `Layout.Editor.clickSlop` (a drag).
    private func followsClick(from event: NSEvent) -> Bool {
        guard let window else { return false }
        let start = event.locationInWindow
        while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            if next.type == .leftMouseUp { return true }
            let point = next.locationInWindow
            if hypot(point.x - start.x, point.y - start.y) > Layout.Editor.clickSlop { return false }
        }
        return false
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        updateCursor(for: event)
    }

    override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        updateCursor(for: event)
    }

    /// An arrow over a box and an image; a pointing hand over what a click opens, and over any
    /// link while ⌘ is held.
    private func updateCursor(for event: NSEvent) {
        guard let window, window.isKeyWindow else { return }
        let location = window.mouseLocationOutsideOfEventStream
        switch clickTarget(atWindowPoint: location) {
        case .checkbox?, .image?:
            NSCursor.arrow.set()
        case .link?, .webEmbed?:
            NSCursor.pointingHand.set()
        case nil:
            if event.modifierFlags.contains(.command), let index = characterIndex(atWindowPoint: location),
               coordinator?.openableLink(at: index) != nil {
                NSCursor.pointingHand.set()
            }
        }
    }

    private func characterIndex(atWindowPoint location: NSPoint) -> Int? {
        guard let layoutManager, let textContainer else { return nil }
        var point = convert(location, from: nil)
        guard bounds.contains(point) else { return nil }
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs,
              layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).contains(point)
        else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    // MARK: Lists

    /// Return in a list item goes on with the list; Shift-Return is a plain line break (T10).
    override func insertNewline(_ sender: Any?) {
        // Return on a selected image opens a new line under it instead of replacing it (plan 020).
        if let image = selectedImageRange {
            setSelectedRange(NSRange(location: NSMaxRange(image), length: 0))
            insertText("\n", replacementRange: selectedRange())
            return
        }
        guard !hasMarkedText(), NSApp.currentEvent?.modifierFlags.contains(.shift) != true else {
            super.insertNewline(sender)
            return
        }
        let selected = selectedRange()
        let selection = selected.location..<NSMaxRange(selected)
        if let change = document.map({ MarkdownEdit.newline(in: $0, selection: selection) }) ?? MarkdownEdit.newline(in: string, selection: selection) {
            apply(change)
        } else {
            super.insertNewline(sender)
        }
    }

    /// Tab moves a list item in, Shift-Tab out (A7); elsewhere they do what they always do.
    override func insertTab(_ sender: Any?) {
        let selected = selectedRange()
        let selection = selected.location..<NSMaxRange(selected)
        if !hasMarkedText(), let change = document.map({ MarkdownEdit.indent(in: $0, selection: selection) })
            ?? MarkdownEdit.indent(in: string, selection: selection) {
            apply(change)
        } else {
            super.insertTab(sender)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        let selected = selectedRange()
        let selection = selected.location..<NSMaxRange(selected)
        if !hasMarkedText(), let change = document.map({ MarkdownEdit.outdent(in: $0, selection: selection) })
            ?? MarkdownEdit.outdent(in: string, selection: selection) {
            apply(change)
        } else {
            super.insertBacktab(sender)
        }
    }

    // MARK: Undo

    /// Undo while the cursor is in the text: first what was typed here; when there is
    /// nothing typed to take back, the window's last step (a tag, a link, an earlier edit).
    @objc func undo(_ sender: Any?) {
        if let typing = coordinator?.typingUndo, typing.canUndo {
            typing.undo()
        } else {
            window?.undoManager?.undo()
        }
    }

    @objc func redo(_ sender: Any?) {
        if let typing = coordinator?.typingUndo, typing.canRedo {
            typing.redo()
        } else {
            window?.undoManager?.redo()
        }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)):
            coordinator?.typingUndo.canUndo == true || window?.undoManager?.canUndo == true
        case #selector(redo(_:)):
            coordinator?.typingUndo.canRedo == true || window?.undoManager?.canRedo == true
        // The context menu's own items: the text view's validation turns off some it does not know.
        case #selector(copyLink(_:)), #selector(editLink(_:)), #selector(quickLookImage(_:)):
            true
        case #selector(insertNoteLink(_:)):
            coordinator?.parent.noteLinks != nil
        default:
            super.validateUserInterfaceItem(item)
        }
    }

    // MARK: Context menu

    /// The context menu: "Edit with AI…" first, then what the link, card or image under the
    /// pointer offers (plan 020), then the system's items.
    override func menu(for event: NSEvent) -> NSMenu? {
        // The system's menu selects the word under the pointer; on a link, a card or an image the
        // cursor stays where it was, so the line keeps showing them.
        let keepsSelection = clickTarget(atWindowPoint: event.locationInWindow).map { if case .checkbox = $0 { false } else { true } } ?? false
        let selection = selectedRanges
        let menu = super.menu(for: event)
        if keepsSelection, selectedRanges != selection { selectedRanges = selection }
        guard let menu else { return menu }
        var items: [NSMenuItem] = []
        if let title = coordinator?.parent.aiEdit?.menuTitle, string.contains(where: { !$0.isWhitespace }) {
            items.append(menuItem(title, #selector(editWithAI(_:))))
        }
        if let index = characterIndex(under: event), let link = coordinator?.document.link(at: index),
           let url = link.openableOrAttachmentURL {
            items += linkItems(for: url, range: NSRange(location: link.range.lowerBound, length: link.range.count))
        } else if let (box, range) = embed(atWindowPoint: event.locationInWindow) {
            if let address = box.address, let url = MarkdownLink(0..<0, target: address).openableURL {
                items += linkItems(for: url, range: range)
            } else if case let .image(_, id?) = box.content {
                items.append(menuItem(String(localized: "Quick Look"), #selector(quickLookImage(_:)), id))
                items += fileItems(for: id)
            }
        }
        // After what the pointer is on: a new link to a note (plan 023).
        if coordinator?.parent.noteLinks != nil {
            items.append(menuItem(String(localized: "Link to Note…"), #selector(insertNoteLink(_:))))
        }
        for (position, item) in items.enumerated() { menu.insertItem(item, at: position) }
        if !items.isEmpty { menu.insertItem(.separator(), at: items.count) }
        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, _ value: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = value
        return item
    }

    /// Open · Copy · Edit for a web address; the file's items for an attachment.
    private func linkItems(for url: URL, range: NSRange) -> [NSMenuItem] {
        if let id = AttachmentReference.id(fromTarget: url.absoluteString) { return fileItems(for: id) }
        // A link to a note: there is no address to copy.
        if NoteReference.id(fromTarget: url.absoluteString) != nil {
            return [
                menuItem(String(localized: "Open Note"), #selector(openLink(_:)), url),
                menuItem(String(localized: "Edit Link"), #selector(editLink(_:)), NSValue(range: range)),
            ]
        }
        return [
            menuItem(String(localized: "Open Link"), #selector(openLink(_:)), url),
            menuItem(String(localized: "Copy Link"), #selector(copyLink(_:)), url),
            menuItem(String(localized: "Edit Link"), #selector(editLink(_:)), NSValue(range: range)),
        ]
    }

    private func fileItems(for id: UUID) -> [NSMenuItem] {
        [
            menuItem(String(localized: "Open File"), #selector(openLink(_:)), URL(string: AttachmentReference.target(for: id))),
            menuItem(String(localized: "Save File…"), #selector(saveAttachment(_:)), id),
        ]
    }

    @objc func editWithAI(_ sender: Any?) {
        coordinator?.showAIEdit()
    }

    @objc func openLink(_ sender: Any?) {
        guard let url = (sender as? NSMenuItem)?.representedObject as? URL else { return }
        open(url)
    }

    /// Opens what a link leads to: a note of the app (plan 023), one of its files, or an address.
    /// A link to a note that is gone does nothing.
    private func open(_ url: URL) {
        guard let id = NoteReference.id(fromTarget: url.absoluteString) else { return NoteLinkOpener.open(url) }
        guard let links = coordinator?.parent.noteLinks, links.title(id) != nil else { return }
        links.open(id)
    }

    @objc func quickLookImage(_ sender: Any?) {
        guard let id = (sender as? NSMenuItem)?.representedObject as? UUID else { return }
        showQuickLook(id)
    }

    /// Puts the address on the pasteboard: a mail link as the address alone.
    @objc func copyLink(_ sender: Any?) {
        guard let url = (sender as? NSMenuItem)?.representedObject as? URL else { return }
        let text = url.scheme?.lowercased() == "mailto" ? String(url.absoluteString.dropFirst("mailto:".count)) : url.absoluteString
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, .URL], owner: nil)
        pasteboard.setString(text, forType: .string)
        (url as NSURL).write(to: pasteboard)
    }

    /// Selects the link's text, so its line shows the Markdown as written (D-126).
    @objc func editLink(_ sender: Any?) {
        guard let range = ((sender as? NSMenuItem)?.representedObject as? NSValue)?.rangeValue,
              NSMaxRange(range) <= (string as NSString).length else { return }
        window?.makeFirstResponder(self)
        setSelectedRange(range)
        scrollRangeToVisible(range)
    }

    @objc func saveAttachment(_ sender: Any?) {
        guard let id = (sender as? NSMenuItem)?.representedObject as? UUID else { return }
        NoteEmbeds.shared.save(id, from: window)
    }

    // MARK: Images, files and link cards (plan 016)

    /// The image or card drawn at a point of the window, and the characters of its line: over the
    /// picture of an image, over the whole card.
    func embed(atWindowPoint location: NSPoint) -> (MarkdownEmbedBox, NSRange)? {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        var point = convert(location, from: nil)
        guard bounds.contains(point) else { return nil }
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        // The line under the point: its text is too small to be hit, so the line's first character
        // tells whether it is drawn as an image or a card.
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        var lineGlyphs = NSRange()
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &lineGlyphs)
        let index = layoutManager.characterIndexForGlyph(at: lineGlyphs.location)
        guard index < storage.length else { return nil }
        var range = NSRange()
        guard let box = storage.attribute(.markdownEmbed, at: index, effectiveRange: &range) as? MarkdownEmbedBox else { return nil }
        let padding = textContainer.lineFragmentPadding
        let line = NSRect(x: fragment.minX + padding, y: fragment.minY, width: fragment.width - 2 * padding, height: fragment.height)
        return box.contentRect(in: line).contains(point) ? (box, range) : nil
    }

    // MARK: A selected image (plan 020)

    /// The line of the image that is selected, without its line break: the editor has the keyboard
    /// and the selection is the line of an image of the note — alone, or with the line break
    /// after or before it (as ⌘Z selects an image line it puts back). Read from the text, so it
    /// holds while the line is still shown as written.
    var selectedImageRange: NSRange? {
        guard window?.firstResponder === self, let document else { return nil }
        let selected = selectedRange()
        guard selected.length > 0 else { return nil }
        // The line the selection starts on, and the next one (when it starts with a line break).
        let starts = [selected.location, min(selected.location + 1, document.length)]
        for line in Set(starts.map { document.lineRange(containing: $0) }) {
            let embeds = MarkdownEmbeds.embeds(in: document, lines: line.lowerBound..<(line.upperBound + 1))
            guard let embed = embeds.first(where: { $0.lineRange.lowerBound == line.lowerBound }), case .image = embed.kind else { continue }
            let range = NSRange(location: embed.lineRange.lowerBound, length: embed.lineRange.count)
            let withBreakAfter = NSRange(location: range.location, length: range.length + 1)
            let withBreakBefore = NSRange(location: range.location - 1, length: range.length + 1)
            if [range, withBreakAfter, withBreakBefore].contains(selected) { return range }
        }
        return nil
    }

    /// The image whose ring was drawn last: drawn again when the selection or the keyboard moves.
    private var ringedImage: NSRange?

    func selectImage(_ range: NSRange) {
        window?.makeFirstResponder(self)
        setSelectedRange(range)
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        updateImageRing()
    }

    /// Redraws the lines of the image that lost its ring and the one that got it.
    func updateImageRing() {
        let new = selectedImageRange
        guard new != ringedImage, let layoutManager, let storage = textStorage else { return }
        (layoutManager as? MarkdownLayoutManager)?.selectedImage = new
        for range in [ringedImage, new].compactMap({ $0 }) where NSMaxRange(range) <= storage.length {
            layoutManager.invalidateDisplay(forCharacterRange: range)
        }
        ringedImage = new
    }

    /// ⌫ and Delete remove a selected image with its line; ⌘Z brings it back.
    override func deleteBackward(_ sender: Any?) {
        if !deleteSelectedImage() { super.deleteBackward(sender) }
    }

    override func deleteForward(_ sender: Any?) {
        if !deleteSelectedImage() { super.deleteForward(sender) }
    }

    private func deleteSelectedImage() -> Bool {
        guard let image = selectedImageRange else { return false }
        let text = string as NSString
        var range = image
        if selectedRange().length > image.length {
            insertText("", replacementRange: selectedRange())
            return true
        }
        if NSMaxRange(range) < text.length {
            range.length += 1
        } else if range.location > 0 {
            range.location -= 1
            range.length += 1
        }
        insertText("", replacementRange: range)
        return true
    }

    /// The arrow keys leave a selected image for the line before or after it, which keeps the
    /// image shown; Space shows it in Quick Look.
    override func keyDown(with event: NSEvent) {
        guard let image = selectedImageRange,
              event.modifierFlags.isDisjoint(with: [.command, .shift, .option, .control]) else {
            super.keyDown(with: event)
            return
        }
        let length = (string as NSString).length
        switch event.keyCode {
        case 123, 126: // ← ↑ — the end of the line before
            setSelectedRange(NSRange(location: max(0, image.location - 1), length: 0))
        case 124, 125: // → ↓ — the start of the line after
            setSelectedRange(NSRange(location: min(length, NSMaxRange(image) + 1), length: 0))
        case 49: // Space
            if let id = imageID(at: image.location) { showQuickLook(id) }
        default:
            super.keyDown(with: event)
        }
    }

    private func imageID(at index: Int) -> UUID? {
        guard let box = textStorage?.attribute(.markdownEmbed, at: index, effectiveRange: nil) as? MarkdownEmbedBox,
              case let .image(_, id?) = box.content else { return nil }
        return id
    }

    // MARK: Quick Look (plan 020)

    private var quickLookURL: URL?

    /// Shows an image of the note in Quick Look, or closes Quick Look when it shows it already.
    func showQuickLook(_ id: UUID) {
        let panel = QLPreviewPanel.shared()!
        if panel.isVisible, quickLookURL == NoteEmbeds.shared.previewURL(id) {
            panel.orderOut(nil)
            return
        }
        guard let url = NoteEmbeds.shared.previewURL(id) else { return }
        quickLookURL = url
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
    }

    // Quick Look asks these on the main thread; AppKit declares them without an actor.
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        MainActor.assumeIsolated { quickLookURL != nil }
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = self
            panel.delegate = self
            panel.reloadData()
        }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = nil
            panel.delegate = nil
            quickLookURL = nil
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        // A new width wraps the text again: the line at the top stays there (plan 019).
        let top = abs(newSize.width - frame.width) > 0.5 ? coordinator?.widthWillChange() : nil
        super.setFrameSize(newSize)
        updateColumn()
        coordinator?.widthChanged()
        if let top {
            DispatchQueue.main.async { [weak self] in self?.coordinator?.scrollToLine(at: top) }
        }
        if window != nil { DispatchQueue.main.async { [weak self] in self?.coordinator?.restorePlaceIfNeeded() } }
    }

    /// Files and images are read first (plan 016); an image that comes with text (cells copied
    /// from a spreadsheet) is pasted as the text.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [.fileURL, .png, .tiff] + super.readablePasteboardTypes
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        switch type {
        case .fileURL:
            if let coordinator, coordinator.insertAttachments(from: pboard, in: self) { return true }
            return super.readSelection(from: pboard, type: .string)
        case .png, .tiff:
            if pboard.string(forType: .string) != nil { return super.readSelection(from: pboard, type: .string) }
            if let coordinator, coordinator.insertAttachments(from: pboard, in: self) { return true }
            return false
        default:
            return super.readSelection(from: pboard, type: type)
        }
    }

    /// A web address pasted over selected text makes the text a link to it (plan 016).
    override func paste(_ sender: Any?) {
        let selected = selectedRange()
        let pasteboard = NSPasteboard.general
        if selected.length > 0, pasteboard.availableType(from: [.fileURL]) == nil,
           let address = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !address.contains(where: \.isWhitespace), MarkdownLink(0..<0, target: address).openableURL != nil {
            let text = (string as NSString).substring(with: selected)
            if !text.contains(where: \.isNewline), !text.contains("]") {
                insertText("[\(text)](\(address))", replacementRange: selected)
                return
            }
        }
        super.paste(sender)
    }

    // MARK: Commands of the Edit and Task menus

    /// Edit → Open Link: the link the cursor is in.
    @objc func openLinkAtCursor(_ sender: Any?) {
        let offset = selectedRange().location
        guard let url = coordinator?.document.link(at: offset, includingEnd: true)?.openableOrAttachmentURL else { return }
        open(url)
    }

    /// Edit → Link to Note… (⌥⌘L): the picker of notes at the cursor; the selection becomes the
    /// link's text (plan 023).
    @objc func insertNoteLink(_ sender: Any?) {
        coordinator?.showNoteLinkPicker(replacing: selectedRange(), keepsText: true)
    }

    /// Typing the second "[" of "[[" opens the picker of notes; the picked note's link takes the
    /// place of the two brackets (plan 023).
    override func insertText(_ string: Any, replacementRange: NSRange) {
        super.insertText(string, replacementRange: replacementRange)
        guard (string as? String) == "[", coordinator?.parent.noteLinks != nil, !hasMarkedText() else { return }
        let cursor = selectedRange()
        guard cursor.length == 0, cursor.location >= 2,
              (self.string as NSString).substring(with: NSRange(location: cursor.location - 2, length: 2)) == "[["
        else { return }
        coordinator?.showNoteLinkPicker(replacing: NSRange(location: cursor.location - 2, length: 2), keepsText: false)
    }

    /// Task → Mark as Completed (⌘↩) on a checklist line: its box (A5, T9).
    @objc func toggleCheckboxAtCursor(_ sender: Any?) {
        let offset = selectedRange().location
        guard let box = document.map({ MarkdownEdit.checkbox(in: $0, onLineAt: offset) }) ?? MarkdownEdit.checkbox(in: string, onLineAt: offset)
        else { return }
        coordinator?.toggleCheckbox(box)
    }

    /// Edit → Bold (⌘B): `**` around the selection, or away from it.
    @objc func toggleBold(_ sender: Any?) {
        toggle("**")
    }

    /// Edit → Italic (⌘I): `_` around the selection, or away from it.
    @objc func toggleItalic(_ sender: Any?) {
        toggle("_")
    }

    /// Edit → Strikethrough (⇧⌘X): `~~` around the selection, or away from it.
    @objc func toggleStrikethrough(_ sender: Any?) {
        toggle("~~")
    }

    /// Edit → Checklist Item (⌘L): the lines become checklist items, or stop being ones.
    @objc func toggleChecklist(_ sender: Any?) {
        let selected = selectedRange()
        let selection = selected.location..<NSMaxRange(selected)
        apply(document.map { MarkdownEdit.toggleChecklist(in: $0, selection: selection) } ?? MarkdownEdit.toggleChecklist(in: string, selection: selection))
    }

    private func toggle(_ mark: String) {
        let selected = selectedRange()
        let selection = selected.location..<NSMaxRange(selected)
        apply(document.map { MarkdownEdit.toggle(mark, in: $0, selection: selection) } ?? MarkdownEdit.toggle(mark, in: string, selection: selection))
    }
}

extension MarkdownTextView: @preconcurrency QLPreviewPanelDataSource, @preconcurrency QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        quickLookURL == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        quickLookURL as NSURL?
    }

    /// Space closes Quick Look, as in Finder.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, event.keyCode == 49 else { return false }
        panel.orderOut(nil)
        return true
    }
}

extension FocusedValues {
    /// Set while the cursor is in a Markdown editor: Edit → Bold and Italic are enabled.
    @Entry var markdownEditorIsActive: Bool?
    /// What the cursor of the Markdown editor with the keyboard is on (plan 013).
    @Entry var markdownCursor: MarkdownCursor?
    /// Set while the keyboard is in a Markdown editor or in its find bar (plan 018): Edit → Find…
    /// searches that text.
    @Entry var markdownFinder: MarkdownFinder?
}

/// Edit → Bold (⌘B), Italic (⌘I), Strikethrough (⇧⌘X), Checklist Item (⌘L) and Open Link. There
/// is no formatting bar (DESIGN.md §4): the shortcuts put the Markdown marks into the text.
/// After them, "Edit with AI…" (⌘J) for the text of the task or note on screen (plan 008).
struct MarkdownCommands: Commands {
    @FocusedValue(\.markdownEditorIsActive) private var isActive
    @FocusedValue(\.markdownCursor) private var cursor
    @FocusedValue(\.aiEditTarget) private var aiEditTarget

    var body: some Commands {
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Bold") {
                NSApp.sendAction(#selector(MarkdownTextView.toggleBold(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("b", modifiers: .command)
            .disabled(isActive != true)
            Button("Italic") {
                NSApp.sendAction(#selector(MarkdownTextView.toggleItalic(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("i", modifiers: .command)
            .disabled(isActive != true)
            Button("Strikethrough") {
                NSApp.sendAction(#selector(MarkdownTextView.toggleStrikethrough(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("x", modifiers: [.command, .shift])
            .disabled(isActive != true)
            Button("Checklist Item") {
                NSApp.sendAction(#selector(MarkdownTextView.toggleChecklist(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(isActive != true)
            Button("Open Link") {
                NSApp.sendAction(#selector(MarkdownTextView.openLinkAtCursor(_:)), to: nil, from: nil)
            }
            .disabled(isActive != true || cursor?.link == nil)
            // ⌥⌘L, next to Link… (⇧⌘L): "[[" does the same while typing, but the Azerbaijani
            // keyboard has no "[" key (plan 023).
            Button("Link to Note…") {
                NSApp.sendAction(#selector(MarkdownTextView.insertNoteLink(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("l", modifiers: [.command, .option])
            .disabled(isActive != true)
            Divider()
            Button("Edit with AI…") { aiEditTarget?.open() }
                .keyboardShortcut("j", modifiers: .command)
                .disabled(aiEditTarget?.isAvailable != true)
        }
    }
}

extension NSAttributedString.Key {
    /// A Markdown mark the preview leaves out of the layout (plan 013).
    static let markdownHidden = NSAttributedString.Key("deskmate.markdown.hidden")
    /// A list mark drawn as "•".
    static let markdownBullet = NSAttributedString.Key("deskmate.markdown.bullet")
    /// A "[ ]" drawn as a box; the value says whether it is checked.
    static let markdownCheckbox = NSAttributedString.Key("deskmate.markdown.checkbox")
    /// A quote line: a bar is drawn beside it.
    static let markdownQuote = NSAttributedString.Key("deskmate.markdown.quote")
    /// A rule line: a thin line is drawn across it.
    static let markdownRule = NSAttributedString.Key("deskmate.markdown.rule")
    /// A line drawn as an image or a link's card (plan 016); the value is a `MarkdownEmbedBox`.
    static let markdownEmbed = NSAttributedString.Key("deskmate.markdown.embed")
}

/// Fonts, colors and preview attributes of the styled text.
@MainActor
enum MarkdownAttributes {
    /// The font of a hidden mark at the start of a line: no width worth seeing, no line height.
    static let hiddenFont = NSFont.systemFont(ofSize: 0.01)

    static func base(scale: CGFloat) -> [NSAttributedString.Key: Any] {
        [.font: Typography.Editor.body(scale: scale), .foregroundColor: NSColor.labelColor]
    }

    /// Styles `storage` from `document`: the lines in `open` as written, the others as the
    /// preview shows them. With `region`, only the lines that touch it. Call inside an editing
    /// session of the storage.
    /// `inEditor` is for the text of an editor (plan 018): it has the size chosen in Settings and
    /// its heading lines get room above them. A text that is only shown in this style — an
    /// answer of the agent — keeps the system's size.
    static func apply(
        to storage: NSTextStorage, document: MarkdownDocument, open: Range<Int>?, region: Range<Int>? = nil,
        embedWidth: CGFloat? = nil, inEditor: Bool = false
    ) {
        let scale = inEditor ? Typography.Editor.scale : 1
        let spacesHeadings = inEditor
        guard document.length == storage.length else { return }
        let lines = region.map { document.lineRange(containing: $0.lowerBound).lowerBound..<document.lineRange(containing: $0.upperBound).upperBound }
            ?? 0..<storage.length
        // The line break after the last line too, so a paragraph style covers the whole paragraph.
        let upper = min(lines.upperBound + 1, storage.length)
        let whole = NSRange(location: lines.lowerBound, length: upper - lines.lowerBound)
        storage.setAttributes(base(scale: scale), range: whole)
        // Spans lie within their line: the ones of these lines start in them (plan 019).
        for span in document.spans(startingIn: lines.lowerBound..<max(upper, lines.lowerBound + 1)) {
            let clipped = span.range.clamped(to: lines.lowerBound..<upper)
            let range = NSRange(location: clipped.lowerBound, length: clipped.count)
            guard range.length > 0, NSMaxRange(range) <= storage.length else { continue }
            switch span.style {
            case let .heading(level):
                storage.addAttribute(.font, value: Typography.Editor.heading(level, scale: scale), range: range)
                // Room above the heading, open or closed, so the line does not jump when the cursor
                // comes to it; the first line of a text starts at the top.
                let line = document.lineRange(containing: span.range.lowerBound)
                if spacesHeadings, line.lowerBound > 0 {
                    let paragraph = NSRange(location: line.lowerBound, length: min(line.upperBound + 1, storage.length) - line.lowerBound)
                    storage.addAttribute(.paragraphStyle, value: headingStyle, range: paragraph)
                }
            case .bold:
                addTrait(.bold, to: storage, in: range)
            case .italic:
                addTrait(.italic, to: storage, in: range)
            case .code:
                storage.addAttribute(.font, value: Typography.Editor.code(scale: scale), range: range)
            case .strikethrough:
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case .link:
                storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: range)
            case .marker:
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: range)
            }
        }
        let presentation = document.presentation(open: open, region: region)
        func nsRange(_ range: Range<Int>) -> NSRange { NSRange(location: range.lowerBound, length: range.count) }
        let text = storage.string as NSString
        for range in presentation.hidden {
            if range.lowerBound == 0 || text.character(at: range.lowerBound - 1) == 0x0A {
                // At the start of a line a glyph-less mark would join the line above (the arrow keys
                // then step past its end): it stays in the line, too small and clear to be seen.
                storage.addAttributes([.font: hiddenFont, .foregroundColor: NSColor.clear], range: nsRange(range))
            } else {
                storage.addAttribute(.markdownHidden, value: true, range: nsRange(range))
            }
        }
        for range in presentation.bullets {
            storage.addAttributes([.markdownBullet: true, .foregroundColor: NSColor.clear], range: nsRange(range))
        }
        for box in presentation.checkboxes {
            storage.addAttributes([.markdownCheckbox: box.isChecked, .foregroundColor: NSColor.clear], range: nsRange(box.range))
            if box.isChecked, !box.content.isEmpty {
                storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: nsRange(box.content))
            }
        }
        let quoteStyle = NSMutableParagraphStyle()
        quoteStyle.firstLineHeadIndent = Layout.Editor.quoteIndent
        quoteStyle.headIndent = Layout.Editor.quoteIndent
        for line in presentation.quotes {
            let paragraph = NSRange(location: line.lowerBound, length: min(line.upperBound + 1, storage.length) - line.lowerBound)
            storage.addAttributes([.markdownQuote: true, .paragraphStyle: quoteStyle], range: paragraph)
        }
        for line in presentation.rules {
            // The marks stay in the layout, unseen, so the line keeps its height.
            storage.removeAttribute(.markdownHidden, range: nsRange(line))
            storage.addAttributes(
                [.markdownRule: true, .foregroundColor: NSColor.clear, .font: Typography.Editor.body(scale: scale)], range: nsRange(line)
            )
        }
        for link in presentation.links {
            // The address is seen before anything opens (T13).
            storage.addAttribute(.toolTip, value: link.target, range: nsRange(link.range))
        }
        if let embedWidth { applyEmbeds(to: storage, document: document, open: open, lines: lines.lowerBound..<upper, width: embedWidth) }
    }

    private static let headingStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = Layout.Editor.headingSpacing
        return style
    }()

    /// Lines that are only an image or only a web address, away from the cursor, are drawn as the
    /// image or the link's card (plan 016): their text stays in the layout, unseen, and the line
    /// is as tall as what is drawn.
    private static func applyEmbeds(to storage: NSTextStorage, document: MarkdownDocument, open: Range<Int>?, lines: Range<Int>, width: CGFloat) {
        let embeds = MarkdownEmbeds.embeds(in: document, lines: lines.lowerBound..<(lines.upperBound + 1))
        for embed in embeds where embed.lineRange.overlaps(lines) && !embed.lineRange.isEmpty {
            // The cursor's line shows what is written (D-126).
            if let open, open.overlaps(embed.lineRange) { continue }
            guard let box = MarkdownEmbedBox(embed.kind, width: width) else { continue }
            let range = NSRange(location: embed.lineRange.lowerBound, length: embed.lineRange.count)
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = box.height
            style.maximumLineHeight = box.height
            storage.removeAttribute(.markdownHidden, range: range)
            storage.removeAttribute(.toolTip, range: range)
            storage.addAttributes(
                [.font: hiddenFont, .foregroundColor: NSColor.clear, .paragraphStyle: style, .markdownEmbed: box],
                range: range
            )
        }
    }

    /// Adds bold or italic to whatever font the range has (a heading stays a heading).
    private static func addTrait(_ trait: NSFontDescriptor.SymbolicTraits, to storage: NSTextStorage, in range: NSRange) {
        storage.enumerateAttribute(.font, in: range) { value, subrange, _ in
            guard let font = value as? NSFont else { return }
            let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(trait))
            if let styled = NSFont(descriptor: descriptor, size: font.pointSize) {
                storage.addAttribute(.font, value: styled, range: subrange)
            }
        }
    }
}

/// The layout of `MarkdownEditor` (plan 013, T1): hidden marks get no glyph, list marks become
/// "•", and boxes, quote bars and rules are drawn behind the text.
final class MarkdownLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    /// The characters of the selected image, drawn with a ring (plan 020); set by the text view.
    var selectedImage: NSRange?

    /// A selected image shows its ring, not the selection's color over its unseen text.
    override func fillBackgroundRectArray(_ rectArray: UnsafePointer<NSRect>, count rectCount: Int, forCharacterRange charRange: NSRange, color: NSColor) {
        // The image's line and the line breaks beside it.
        if let selectedImage, NSIntersectionRange(charRange, NSRange(location: max(0, selectedImage.location - 1), length: selectedImage.length + 2)).length > 0 { return }
        super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
    }

    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        delegate = self
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>,
        font: NSFont,
        forGlyphRange glyphRange: NSRange
    ) -> Int {
        guard let storage = layoutManager.textStorage, glyphRange.length > 0 else { return 0 }
        let first = characterIndexes[0]
        let last = characterIndexes[glyphRange.length - 1]
        let span = NSRange(location: first, length: last - first + 1)
        var hasPreview = false
        storage.enumerateAttributes(in: span) { attributes, _, stop in
            if attributes[.markdownHidden] != nil {
                hasPreview = true
                stop.pointee = true
            }
        }
        guard hasPreview else { return 0 }
        let newGlyphs = Array(UnsafeBufferPointer(start: glyphs, count: glyphRange.length))
        var newProperties = Array(UnsafeBufferPointer(start: properties, count: glyphRange.length))
        for index in 0..<glyphRange.length where storage.attribute(.markdownHidden, at: characterIndexes[index], effectiveRange: nil) != nil {
            newProperties[index] = .null
        }
        layoutManager.setGlyphs(newGlyphs, properties: newProperties, characterIndexes: characterIndexes, font: font, forGlyphRange: glyphRange)
        return glyphRange.length
    }

    /// Spreads the lines (plan 018): each line is taller by a share of its own height, with its
    /// text in the middle of the room it got — so the cursor and the selection stay even around
    /// the text. A line that is an image or a card keeps the height it was given.
    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        guard let storage = layoutManager.textStorage, glyphRange.length > 0 else { return false }
        let characters = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        guard characters.location < storage.length,
              storage.attribute(.markdownEmbed, at: characters.location, effectiveRange: nil) == nil
        else { return false }
        // The tallest font of the line: a hidden mark at its start has a font too small to count.
        var natural: CGFloat = 0
        storage.enumerateAttribute(.font, in: characters) { value, _, _ in
            guard let font = value as? NSFont, font.pointSize >= 1 else { return }
            natural = max(natural, layoutManager.defaultLineHeight(for: font))
        }
        let extra = (natural * Layout.Editor.lineSpacing).rounded()
        guard extra > 0 else { return false }
        lineFragmentRect.pointee.size.height += extra
        lineFragmentUsedRect.pointee.size.height += extra
        baselineOffset.pointee += (extra / 2).rounded(.down)
        return true
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, let container = textContainers.first else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.markdownQuote, in: characters) { value, range, _ in
            guard value != nil else { return }
            // From the first glyph that is drawn: hidden "> " marks belong to no line of their own.
            var start = range.location
            while start < NSMaxRange(range), (storage.attribute(.font, at: start, effectiveRange: nil) as? NSFont)?.pointSize ?? 1 < 1 { start += 1 }
            let drawn = NSRange(location: start, length: NSMaxRange(range) - start)
            guard drawn.length > 0 else { return }
            NSColor.separatorColor.setFill()
            enumerateLineFragments(forGlyphRange: glyphRange(forCharacterRange: drawn, actualCharacterRange: nil)) { rect, _, _, _, _ in
                NSRect(
                    x: origin.x + rect.minX + Layout.Editor.quoteBarInset,
                    y: origin.y + rect.minY,
                    width: Layout.Editor.quoteBarWidth,
                    height: rect.height
                ).fill()
            }
        }
        storage.enumerateAttribute(.markdownRule, in: characters) { value, range, _ in
            guard value != nil else { return }
            NSColor.separatorColor.setFill()
            enumerateLineFragments(forGlyphRange: glyphRange(forCharacterRange: range, actualCharacterRange: nil)) { rect, _, _, _, _ in
                NSRect(
                    x: origin.x + rect.minX + container.lineFragmentPadding,
                    y: origin.y + rect.midY.rounded(.down),
                    width: rect.width - 2 * container.lineFragmentPadding,
                    height: Layout.Editor.ruleWidth
                ).fill()
            }
        }
        // A list mark: its own glyph stays in the layout, unseen, and a dot is drawn over it. (Giving
        // it another glyph made the arrow keys skip short list lines.)
        storage.enumerateAttribute(.markdownBullet, in: characters) { value, range, _ in
            guard value != nil else { return }
            let rect = boundingRect(forGlyphRange: glyphRange(forCharacterRange: range, actualCharacterRange: nil), in: container)
                .offsetBy(dx: origin.x, dy: origin.y)
            let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont ?? NSFont.preferredFont(forTextStyle: .body)
            let dot = NSAttributedString(string: "•", attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor])
            let size = dot.size()
            let baseline = location(forGlyphAt: glyphIndexForCharacter(at: range.location)).y
            let fragment = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            dot.draw(at: NSPoint(
                x: rect.minX + (rect.width - size.width) / 2,
                y: origin.y + fragment.minY + baseline - font.ascender
            ))
        }
        // An image or a link's card (plan 016), in the line its text leaves empty.
        storage.enumerateAttribute(.markdownEmbed, in: characters) { value, range, _ in
            guard let box = value as? MarkdownEmbedBox else { return }
            let fragment = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: range.location), effectiveRange: nil)
            let padding = container.lineFragmentPadding
            let isSelected = selectedImage == range
            box.draw(in: NSRect(
                x: origin.x + fragment.minX + padding, y: origin.y + fragment.minY,
                width: fragment.width - 2 * padding, height: fragment.height
            ), isSelected: isSelected)
        }
        storage.enumerateAttribute(.markdownCheckbox, in: characters) { value, range, _ in
            guard let isChecked = value as? Bool else { return }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
            let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont ?? NSFont.preferredFont(forTextStyle: .body)
            let side = (font.ascender - font.descender) * Layout.Editor.checkboxScale
            let box = NSRect(x: rect.minX + (rect.width - side) / 2, y: rect.midY - side / 2, width: side, height: side)
            let symbol = isChecked ? "checkmark.square.fill" : "square"
            let color: NSColor = isChecked ? .secondaryLabelColor : .labelColor
            guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: side, weight: .regular).applying(.init(paletteColors: [color])))
            else { return }
            image.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}

/// What a line is drawn as instead of its text (plan 016), and how tall it is for the width it has.
final class MarkdownEmbedBox: NSObject {
    enum Content {
        case image(NSImage, attachmentID: UUID?)
        case card(title: String?, host: String, image: NSImage?)
    }

    let content: Content
    /// The address a card or an image address opens.
    let address: String?
    let height: CGFloat
    /// The size the image is drawn at; the card fills the line.
    let imageSize: NSSize

    @MainActor
    init?(_ kind: MarkdownEmbed.Kind, width: CGFloat) {
        let padding = Layout.Editor.embedPadding
        let available = max(width - 2 * padding, 1)
        switch kind {
        case let .image(id):
            guard let image = NoteEmbeds.shared.image(for: id) else { return nil }
            content = .image(image, attachmentID: id)
            address = nil
        case let .webAddress(address):
            switch NoteEmbeds.shared.webEmbed(for: address) {
            case let .image(image)?:
                content = .image(image, attachmentID: nil)
            case let .card(title, host, image)?:
                content = .card(title: title, host: host, image: image)
            case nil:
                return nil
            }
            self.address = address
        }
        switch content {
        case let .image(image, _):
            let natural = image.size
            guard natural.width > 0, natural.height > 0 else { return nil }
            let scale = min(1, available / natural.width, Layout.Editor.imageMaxHeight / natural.height)
            imageSize = NSSize(width: (natural.width * scale).rounded(), height: (natural.height * scale).rounded())
            height = imageSize.height + 2 * padding
        case .card:
            imageSize = NSSize(width: Layout.Editor.cardHeight, height: Layout.Editor.cardHeight)
            height = Layout.Editor.cardHeight + 2 * padding
        }
    }

    /// Where the picture or the card is drawn in the line's rectangle.
    func contentRect(in line: NSRect) -> NSRect {
        let padding = Layout.Editor.embedPadding
        switch content {
        case .image:
            return NSRect(x: line.minX + padding, y: line.minY + padding, width: imageSize.width, height: imageSize.height)
        case .card:
            return NSRect(x: line.minX + padding, y: line.minY + padding, width: line.width - 2 * padding, height: Layout.Editor.cardHeight)
        }
    }

    /// Draws the image or the card in the line's rectangle; a selected image gets a ring in the
    /// accent color (plan 020).
    func draw(in line: NSRect, isSelected: Bool = false) {
        switch content {
        case let .image(image, _):
            let rect = contentRect(in: line)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: Radius.medium, yRadius: Radius.medium).addClip()
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            if isSelected {
                let width = Layout.Editor.imageSelectionWidth
                let ring = rect.insetBy(dx: -width / 2, dy: -width / 2)
                let path = NSBezierPath(roundedRect: ring, xRadius: Radius.medium + width / 2, yRadius: Radius.medium + width / 2)
                path.lineWidth = width
                NSColor.controlAccentColor.setStroke()
                path.stroke()
            }
        case let .card(title, host, image):
            let card = contentRect(in: line)
            let outline = NSBezierPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), xRadius: Radius.medium, yRadius: Radius.medium)
            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            var textX = card.minX + Spacing.m
            if let image {
                let side = card.height
                let size = image.size
                // The picture fills its square, cut to fit.
                let scale = max(side / max(size.width, 1), side / max(size.height, 1))
                let drawn = NSSize(width: size.width * scale, height: size.height * scale)
                let square = NSRect(x: card.minX, y: card.minY, width: side, height: side)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: square).addClip()
                image.draw(
                    in: NSRect(x: square.midX - drawn.width / 2, y: square.midY - drawn.height / 2, width: drawn.width, height: drawn.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
                )
                NSGraphicsContext.restoreGraphicsState()
                textX = square.maxX + Spacing.m
            }
            NSGraphicsContext.restoreGraphicsState()
            NSColor.separatorColor.setStroke()
            outline.lineWidth = Layout.Editor.cardBorderWidth
            outline.stroke()
            let textWidth = card.maxX - Spacing.m - textX
            let titleFont = NSFont.preferredFont(forTextStyle: .body)
            let hostFont = NSFont.preferredFont(forTextStyle: .subheadline)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            let titleText = NSAttributedString(string: title ?? host, attributes: [
                .font: NSFontManager.shared.convert(titleFont, toHaveTrait: .boldFontMask), .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph,
            ])
            let hostText = NSAttributedString(string: host, attributes: [
                .font: hostFont, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph,
            ])
            let lines = title == nil ? [titleText] : [titleText, hostText]
            let total = lines.reduce(0) { $0 + $1.size().height } + CGFloat(lines.count - 1) * Spacing.xs
            var y = card.midY - total / 2
            for text in lines {
                let height = text.size().height
                text.draw(with: NSRect(x: textX, y: y, width: max(textWidth, 1), height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
                y += height + Spacing.xs
            }
        }
    }

    /// Opens what the line shows: the attachment, or the web address.
    @MainActor
    func open() {
        if case let .image(_, id?) = content {
            NoteEmbeds.shared.open(id)
        } else if let address, let url = URL(string: address) {
            NSWorkspace.shared.open(url)
        }
    }
}

extension MarkdownLink {
    /// A web address that may be opened, an attachment of the app (plan 016) as `deskmate:<id>`,
    /// or a note of the app (plan 023) as `deskmate:note/<id>`.
    var openableOrAttachmentURL: URL? {
        openableURL ?? attachmentID.flatMap { URL(string: AttachmentReference.target(for: $0)) }
            ?? noteID.flatMap { URL(string: NoteReference.target(for: $0)) }
    }
}
