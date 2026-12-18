import AppKit
import SwiftUI

struct SubmittableTextView: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var shouldFocusToken: Int
    var selectAllOnFocus: Bool = false
    var onSubmit: () -> Void
    var onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = CustomInputTextView()
        textView.delegate = context.coordinator
        textView.onSubmit = onSubmit
        textView.onEscape = onEscape
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.font = NSFont.systemFont(ofSize: 15.5, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.controlAccentColor.withAlphaComponent(0.28),
            .foregroundColor: NSColor.labelColor
        ]
        textView.textContainerInset = NSSize(width: 0, height: 5)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 2

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 15.5, weight: .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]

        textView.string = text
        textView.placeholderString = placeholder

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }
        textView.onSubmit = onSubmit
        textView.onEscape = onEscape
        textView.placeholderString = placeholder
        textView.textColor = .labelColor

        if textView.string != text {
            textView.string = text
        }
        textView.needsDisplay = true

        if context.coordinator.lastFocusToken != shouldFocusToken {
            context.coordinator.lastFocusToken = shouldFocusToken
            let shouldSelectAll = selectAllOnFocus
            let snapshotText = textView.string
            let applyFocus: (_ isDelayedPass: Bool) -> Void = { [weak textView] isDelayedPass in
                guard let textView, let window = textView.window else { return }
                let wasAlreadyFocused = (window.firstResponder === textView)
                if !wasAlreadyFocused {
                    window.makeKey()
                    window.makeFirstResponder(textView)
                }
                guard textView.string == snapshotText else { return }
                if shouldSelectAll && !textView.string.isEmpty {
                    textView.selectAll(nil)
                } else if !isDelayedPass || !wasAlreadyFocused {
                    let utf16Length = (textView.string as NSString).length
                    textView.setSelectedRange(NSRange(location: utf16Length, length: 0))
                }
            }
            DispatchQueue.main.async { applyFocus(false) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { applyFocus(true) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SubmittableTextView
        weak var textView: CustomInputTextView?
        var lastFocusToken: Int

        init(_ parent: SubmittableTextView) {
            self.parent = parent
            self.lastFocusToken = parent.shouldFocusToken
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            if parent.text != tv.string {
                parent.text = tv.string
            }
            tv.needsDisplay = true
        }
    }
}

final class CustomInputTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onEscape: (() -> Void)?
    var placeholderString: String = ""

    override func paste(_ sender: Any?) {
        // 强制纯文本粘贴，避免网页或飞书的灰底/富文本样式破坏液态玻璃通透感
        pasteAsPlainText(sender)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        if event.keyCode == 36 || event.keyCode == 76 {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if !flags.contains(.shift) && !hasMarkedText() {
                onSubmit?()
                return
            }
        }
        super.keyDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !placeholderString.isEmpty {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let placeholderColor = isDark
                ? NSColor.white.withAlphaComponent(0.46)
                : NSColor.black.withAlphaComponent(0.42)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font ?? NSFont.systemFont(ofSize: 15.5),
                .foregroundColor: placeholderColor
            ]
            let inset = textContainerInset
            let rect = NSRect(
                x: inset.width + (textContainer?.lineFragmentPadding ?? 0) + 1,
                y: inset.height,
                width: bounds.width - 16,
                height: 24
            )
            NSString(string: placeholderString).draw(in: rect, withAttributes: attrs)
        }
    }
}
