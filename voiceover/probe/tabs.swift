import AppKit
import SwiftUI
setvbuf(stdout, nil, _IONBF, 0)
let mode = ProcessInfo.processInfo.environment["MODE"]!

struct Row: View {
    let i: Int
    @State var text = ""
    @State var on = false
    @FocusState var f: Bool
    var body: some View {
        Group {
            if i % 5 == 0 { TextField("t", text: $text).followsFocus() }
            else if i % 2 == 0 { Toggle("c\(i)", isOn: $on).focusable().onKeyPress(.space) { .handled }.followsFocus() }
            else { Button("b\(i)") {}.focusable().onKeyPress(.space) { .handled }.followsFocus() }
        }
        .focused($f).onChange(of: f) { _, n in if n { print("FOCUS", i) } }
    }
}
struct Page: View {
    @State var text = ""
    var body: some View {
        VStack {
            if mode == "plain-id" { Plain() } else {
                FocusScrollView { VStack(alignment: .leading, spacing: 20) { ForEach(0..<14, id: \.self) { Row(i: $0) } }.padding(20) }
            }
            Divider()
            TextField("below", text: $text)
            Button("last") {}.focusable()
        }
        .frame(width: 400, height: 380)
    }
}
struct Plain: View {
    @FocusState var f: Int?
    var body: some View {
        ScrollViewReader { p in
            ScrollView { VStack(alignment: .leading, spacing: 20) { ForEach(0..<14, id: \.self) { i in Button("b\(i)") {}.focusable().focused($f, equals: i).id(i) } }.padding(20) }
                .onChange(of: f) { _, n in if let n { print("FOCUS", n); p.scrollTo(n, anchor: .center) } }
        }
    }
}
struct P: App { var body: some Scene { WindowGroup { Page() } } }
NSApplication.shared.setActivationPolicy(.regular)
DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
P.main()
