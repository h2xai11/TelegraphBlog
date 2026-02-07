//
//  MarkdownEditorView.swift
//  TelegraphBlog
//
//  Markdown text editor with syntax highlighting
//

import SwiftUI
import AppKit

struct MarkdownEditorView: NSViewRepresentable {
    @Binding var content: String
    @Binding var selectedText: String
    @Binding var selectedRange: NSRange?
    @Binding var showAIPanel: Bool
    @Binding var isEditable: Bool
    @Binding var isLocked: Bool
    
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = MarkdownTextView()
        
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        textView.textColor = .labelColor
        textView.backgroundColor = .textBackgroundColor
        textView.allowsUndo = true
        textView.isEditable = isEditable
        textView.isLocked = isLocked
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.string = content
        textView.placeholderText = LocalizationManager.shared.localizedString("Editor Placeholder")
        
        // Setup scroll view
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.documentView = textView
        
        // Configure text container
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        
        // Add padding
        textView.textContainerInset = NSSize(width: 20, height: 20)
        
        // Store reference for context menu
        context.coordinator.textView = textView
        context.coordinator.showAIPanel = $showAIPanel
        
        return scrollView
    }
    
    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }

        if textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }

        if let markdownTextView = textView as? MarkdownTextView {
            if markdownTextView.isLocked != isLocked {
                markdownTextView.isLocked = isLocked
            }
            let placeholder = LocalizationManager.shared.localizedString("Editor Placeholder")
            if markdownTextView.placeholderText != placeholder {
                markdownTextView.placeholderText = placeholder
            }
        }

        if textView.hasMarkedText() {
            return
        }
        
        if textView.string != content {
            let selectedRange = textView.selectedRange()
            textView.string = content
            textView.needsDisplay = true

            let stringLength = (textView.string as NSString).length
            if selectedRange.location != NSNotFound,
               selectedRange.location + selectedRange.length <= stringLength {
                textView.setSelectedRange(selectedRange)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownEditorView
        weak var textView: NSTextView?
        var showAIPanel: Binding<Bool>?
        
        init(_ parent: MarkdownEditorView) {
            self.parent = parent
        }
        
        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.content = textView.string
        }
        
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            
            let range = textView.selectedRange()

            if range.location == NSNotFound {
                parent.selectedRange = nil
                parent.selectedText = ""
                return
            }

            parent.selectedRange = range

            if let swiftRange = Range(range, in: textView.string), !swiftRange.isEmpty {
                parent.selectedText = String(textView.string[swiftRange])
            } else {
                parent.selectedText = ""
            }
        }
    }
}

// MARK: - Custom Text View with Context Menu

class MarkdownTextView: NSTextView {
    var onShowAIPanel: (() -> Void)?
    var isLocked: Bool = false
    var placeholderText: String? {
        didSet {
            needsDisplay = true
        }
    }
    
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()

        if isLocked {
            return menu
        }
        
        // Add separator
        menu.addItem(NSMenuItem.separator())
        
        // AI Assistant
        let aiMenuItem = NSMenuItem(
            title: LocalizationManager.shared.localizedString("AI Assistant..."),
            action: #selector(openAIAssistant),
            keyEquivalent: ""
        )
        aiMenuItem.target = self
        menu.addItem(aiMenuItem)
        
        return menu
    }

    @objc func openAIAssistant() {
        NotificationCenter.default.post(name: .aiAssistantOpen, object: nil)
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        guard string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !hasMarkedText(),
              let placeholderText,
              !placeholderText.isEmpty else {
            return
        }

        let padding = textContainer?.lineFragmentPadding ?? 0
        let origin = textContainerOrigin
        let point = CGPoint(x: origin.x + padding, y: origin.y)

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor(calibratedRed: 128.0 / 255.0, green: 128.0 / 255.0, blue: 128.0 / 255.0, alpha: 1.0)
        ]

        NSAttributedString(string: placeholderText, attributes: attributes).draw(at: point)
    }
}

// MARK: - Notification Name

extension Notification.Name {
    static let aiFunction = Notification.Name("aiFunction")
    static let aiAssistantOpen = Notification.Name("aiAssistantOpen")
}

// MARK: - Preview

#Preview {
    MarkdownEditorView(
        content: .constant("# Hello World\n\nThis is a test."),
        selectedText: .constant(""),
        selectedRange: .constant(nil),
        showAIPanel: .constant(false),
        isEditable: .constant(true),
        isLocked: .constant(false)
    )
    .frame(width: 400, height: 300)
}
