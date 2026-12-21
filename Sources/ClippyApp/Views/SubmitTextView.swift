import AppKit
import SwiftUI

/// NSTextView bridge giving bulletproof instant first-responder focus inside NSPanel,
/// Return-to-submit vs. Shift+Return-for-newline, Escape-to-dismiss, and smooth auto-growing height.
struct SubmitTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var measuredHeight: CGFloat
    let focusRequestToken: Int
    var caretColor: NSColor = .controlAccentColor
    var placeholder: String = "What needs to get done?"
    var minHeight: CGFloat = 38
    var maxHeight: CGFloat = 136
    var onSubmit: () -> Void
    var onDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = ClippyTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.drawsBackground = false
        textView.font = NSFont.systemFont(ofSize: 14, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = caretColor
        textView.textContainerInset = NSSize(width: 7, height: 9)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.lineFragmentPadding = 4

        textView.onSubmitKey = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onSubmit()
        }
        textView.onEscapeKey = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onDismiss()
        }

        textView.string = text
        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView
        context.coordinator.lastFocusToken = focusRequestToken

        DispatchQueue.main.async {
            context.coordinator.recalculateHeight()
            context.coordinator.focusTextView()
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }

        if textView.insertionPointColor != caretColor {
            textView.insertionPointColor = caretColor
        }

        if textView.string != text {
            textView.string = text
            textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            DispatchQueue.main.async {
                context.coordinator.recalculateHeight()
            }
        }

        if context.coordinator.lastFocusToken != focusRequestToken {
            context.coordinator.lastFocusToken = focusRequestToken
            DispatchQueue.main.async {
                context.coordinator.focusTextView()
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SubmitTextView
        weak var textView: ClippyTextView?
        weak var scrollView: NSScrollView?
        var lastFocusToken: Int = -1

        init(parent: SubmitTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            let updated = textView.string
            if parent.text != updated {
                parent.text = updated
            }
            recalculateHeight()
        }

        func focusTextView() {
            guard let textView, let window = textView.window else { return }
            if window.firstResponder !== textView {
                window.makeFirstResponder(textView)
            }
            let length = (textView.string as NSString).length
            textView.setSelectedRange(NSRange(location: length, length: 0))
        }

        func recalculateHeight() {
            guard let textView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else {
                return
            }

            layoutManager.ensureLayout(for: textContainer)
            let usedHeight = layoutManager.usedRect(for: textContainer).height
            let insetHeight = textView.textContainerInset.height * 2
            let rawHeight = ceil(usedHeight + insetHeight)
            let clamped = min(max(rawHeight, parent.minHeight), parent.maxHeight)

            scrollView?.hasVerticalScroller = rawHeight > parent.maxHeight

            if abs(parent.measuredHeight - clamped) >= 1 {
                parent.measuredHeight = clamped
            }
        }
    }

    final class ClippyTextView: NSTextView {
        var onSubmitKey: (() -> Void)?
        var onEscapeKey: (() -> Void)?

        override func doCommand(by commandSelector: Selector) {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let flags = NSApp.currentEvent?.modifierFlags.intersection(.deviceIndependentFlagsMask) ?? []
                if flags.contains(.shift) || flags.contains(.option) {
                    insertNewlineIgnoringFieldEditor(nil)
                } else {
                    onSubmitKey?()
                }
                return
            }

            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                onEscapeKey?()
                return
            }

            super.doCommand(by: commandSelector)
        }
    }
}
