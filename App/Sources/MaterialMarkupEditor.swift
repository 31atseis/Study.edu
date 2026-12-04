import SwiftUI

#if os(iOS)
import UIKit

struct MaterialMarkupEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var cursor: Int?

    func makeUIView(context: Context) -> UITextView {
        let editor = UITextView()
        editor.text = text
        editor.font = UIFont.preferredFont(forTextStyle: .body)
        editor.adjustsFontForContentSizeCategory = true
        editor.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        editor.smartQuotesType = .no
        editor.smartDashesType = .no
        editor.autocorrectionType = .no
        editor.accessibilityLabel = "Текст Markdown и LaTeX"
        editor.delegate = context.coordinator
        return editor
    }

    func updateUIView(_ editor: UITextView, context: Context) {
        context.coordinator.parent = self
        guard editor.text != text else { return }
        context.coordinator.isUpdating = true
        editor.text = text
        context.coordinator.isUpdating = false
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MaterialMarkupEditor
        var isUpdating = false

        init(parent: MaterialMarkupEditor) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.text = textView.text ?? ""
            parent.cursor = textView.selectedRange.location
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.cursor = textView.selectedRange.location
        }
    }
}
#elseif os(macOS)
import AppKit

struct MaterialMarkupEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var cursor: Int?

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.isRichText = false
        editor.font = .systemFont(ofSize: NSFont.systemFontSize)
        editor.string = text
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.textContainerInset = NSSize(width: 8, height: 8)
        editor.setAccessibilityLabel("Текст Markdown и LaTeX")
        editor.delegate = context.coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? NSTextView, editor.string != text else { return }
        context.coordinator.isUpdating = true
        editor.string = text
        context.coordinator.isUpdating = false
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MaterialMarkupEditor
        var isUpdating = false

        init(parent: MaterialMarkupEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating, let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
            parent.cursor = editor.selectedRange().location
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isUpdating, let editor = notification.object as? NSTextView else { return }
            parent.cursor = editor.selectedRange().location
        }
    }
}
#endif
