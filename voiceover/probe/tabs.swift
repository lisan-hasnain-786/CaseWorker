import AppKit
import SwiftUI
setvbuf(stdout, nil, _IONBF, 0)
let full = ProcessInfo.processInfo.environment["MODE"]!.hasSuffix("-fka")
let mode = ProcessInfo.processInfo.environment["MODE"]!.replacingOccurrences(of: "-fka", with: "")
if full {
    let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
    let sel = #selector(getter: NSApplication.isFullKeyboardAccessEnabled)
    class_replaceMethod(NSApplication.self, sel, imp_implementationWithBlock(yes), "c@:")
}

func moveFocus(_ view: NSView, _ event: NSEvent) -> Bool {
    guard event.keyCode == 48 else { return false }
    if event.modifierFlags.contains(.shift) { view.window?.selectPreviousKeyView(view) } else { view.window?.selectNextKeyView(view) }
    return true
}
final class KeyPop: NSPopUpButton {
    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
    override func becomeFirstResponder() -> Bool { print("FOCUS popup"); return super.becomeFirstResponder() }
    override func keyDown(with e: NSEvent) { if e.keyCode == 49 { performClick(nil); return }; if !moveFocus(self, e) { super.keyDown(with: e) } }
}
final class KeySlide: NSSlider {
    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
    override func becomeFirstResponder() -> Bool { print("FOCUS slider"); return super.becomeFirstResponder() }
    override func keyDown(with e: NSEvent) { if !moveFocus(self, e) { super.keyDown(with: e) } }
}
struct Pop: NSViewRepresentable {
    func makeNSView(context: Context) -> KeyPop { let p = KeyPop(frame: .zero, pullsDown: false); p.addItems(withTitles: ["a", "b"]); return p }
    func updateNSView(_ v: KeyPop, context: Context) {}
}
struct Slide: NSViewRepresentable {
    func makeNSView(context: Context) -> KeySlide { KeySlide(value: 1, minValue: 0, maxValue: 2, target: nil, action: nil) }
    func updateNSView(_ v: KeySlide, context: Context) {}
}
struct Page: View {
    @FocusState var f: Int?
    @State var text = ""
    @State var pick = 1
    let count = 14
    var rows: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(0..<count, id: \.self) { i in
                if i % 3 == 0 { TextField("t\(i)", text: $text).focused($f, equals: i).id(i) }
                else { Button("b\(i)") {}.focusable().focused($f, equals: i).id(i) }
            }
        }.padding(20)
    }
    var body: some View {
        Group {
            switch mode {
            case "scroll": ScrollView { rows }
            case "noclip": ScrollView { rows }.scrollClipDisabled()
            case "section": ScrollView { rows.focusSection() }
            case "hosted": Hosted { rows }
            case "follow": ScrollViewReader { p in ScrollView { rows }.onChange(of: f) { _, n in if let n { p.scrollTo(n, anchor: .center) } } }
            case "manual": ScrollViewReader { p in ScrollView { rows }
                .onChange(of: f) { _, n in if let n { p.scrollTo(n, anchor: .center) } }
                .onAppear { NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                    guard e.keyCode == 48 else { return e }
                    f = ((f ?? -1) + (e.modifierFlags.contains(.shift) ? count - 1 : 1)) % count; return nil } } }
            default: VStack {
                TextField("first", text: $text).focused($f, equals: 100)
                Picker("radio", selection: $pick) { Text("one").tag(1); Text("two").tag(2) }.pickerStyle(.radioGroup).focusable().focused($f, equals: 101)
                Pop().fixedSize().focused($f, equals: 102)
                Slide().focused($f, equals: 103)
                Picker("menu", selection: $pick) { Text("one").tag(1); Text("two").tag(2) }.focusable().focused($f, equals: 104)
                Button("last") {}.focusable().focused($f, equals: 105)
            } }
        }
        .frame(width: 400, height: 300)
        .onChange(of: f) { _, n in print("FOCUS", n.map(String.init) ?? "none") }
        .onAppear { f = mode == "controls" ? 100 : 0 }
    }
}
struct Hosted<C: View>: NSViewRepresentable {
    @ViewBuilder var content: C
    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView(); let h = NSHostingView(rootView: content); h.translatesAutoresizingMaskIntoConstraints = false
        s.documentView = h; s.hasVerticalScroller = true
        h.topAnchor.constraint(equalTo: s.contentView.topAnchor).isActive = true
        h.leadingAnchor.constraint(equalTo: s.contentView.leadingAnchor).isActive = true
        h.widthAnchor.constraint(equalTo: s.contentView.widthAnchor).isActive = true
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) { (s.documentView as? NSHostingView<C>)?.rootView = content }
}
struct P: App { var body: some Scene { WindowGroup { Page() } } }
NSApplication.shared.setActivationPolicy(.regular)
DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
P.main()
