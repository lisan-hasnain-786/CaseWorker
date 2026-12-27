import AppKit
import SwiftUI

enum Announcer {
    static func say(_ text: String) {
        // After a panel closes, focus speech would otherwise cut this off.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard let app = NSApp else { return }
            NSAccessibility.post(element: app.mainWindow ?? app, notification: .announcementRequested, userInfo: [
                .announcement: text,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        }
    }
}

/// macOS leaves buttons and checkboxes out of the Tab order unless "Keyboard
/// navigation" is on. This puts them in, and makes Space and Return work.
private struct KeyReachable: ViewModifier {
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if NSApp.isFullKeyboardAccessEnabled {
            content
        } else {
            content.focusable(isEnabled).onKeyPress(keys: [.space, .return], phases: .down) { _ in
                action()
                return .handled
            }
            .followsFocus()
        }
    }
}

extension View {
    func keyReachable(_ action: @escaping () -> Void) -> some View { modifier(KeyReachable(action: action)) }
}

struct ActionButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View { Button(title, action: action).keyReachable(action) }
}

struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.title2.bold()).accessibilityAddTraits(.isHeader).padding(.top, 8) }
}

/// Text to read by line, word and character. macOS only gives an editable view a
/// caret, so this is editable but refuses every change.
struct ReadingView: NSViewRepresentable {
    let text: String
    let label: String

    final class ReadOnlyTextView: NSTextView {
        override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool { false }
        override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
        override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }
    }

    func makeNSView(context: Context) -> NSScrollView {
        let view = ReadOnlyTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 400))
        view.isRichText = false
        view.allowsUndo = false
        view.usesFindBar = true
        view.font = .systemFont(ofSize: 16)
        view.textColor = .textColor
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.isVerticallyResizable = true
        view.autoresizingMask = .width
        view.string = text
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.setAccessibilityLabel(label)
        let scroll = NSScrollView()
        scroll.documentView = view
        scroll.hasVerticalScroller = true
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {}
}
