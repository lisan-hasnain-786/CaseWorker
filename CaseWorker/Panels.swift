import SwiftUI

struct NewCaseView: View {
    @EnvironmentObject var store: CaseStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var goal = ""
    @State private var organization = ""
    @State private var type = CaseType.renewal
    @State private var needsTitle = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("New Case")
            Form {
                TextField("Title", text: $title).focused($isFocused)
                TextField("What do you want to happen?", text: $goal)
                TextField("Who is it with?", text: $organization)
                Picker("Type", selection: $type) { ForEach(CaseType.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.radioGroup)
                    .arrowReachable(CaseType.allCases, selection: $type) { $0.rawValue }
            }
            Text("The type only gives you a starting list of steps.").foregroundStyle(.secondary)
            if needsTitle { Text("Type a title first. For example, Bus pass renewal.") }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).keyReachable { dismiss() }
                Button("Create Case", action: create).keyboardShortcut(.defaultAction).keyReachable(create)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { isFocused = true }
    }

    private func create() {
        // The button is never dimmed: it says what is missing instead.
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            needsTitle = true
            isFocused = true
            Announcer.say("Type a title first")
            return
        }
        store.add(Case(title: title.trimmingCharacters(in: .whitespaces), goal: goal,
                       organization: organization, steps: type.steps))
        dismiss()
        Announcer.say("Case created")
    }
}

extension View {
    /// Lets Tab reach a group of radio buttons, and the arrow keys change it.
    func arrowReachable<T: Equatable>(_ all: [T], selection: Binding<T>, name: @escaping (T) -> String) -> some View {
        focusable(!NSApp.isFullKeyboardAccessEnabled).onMoveCommand { direction in
            let index = all.firstIndex(of: selection.wrappedValue)
            let next: Int
            switch direction {
            case .down, .right: next = (index ?? -1) + 1
            case .up, .left: next = (index ?? all.count) - 1
            @unknown default: return
            }
            guard all.indices.contains(next) else { return }
            selection.wrappedValue = all[next]
            Announcer.say(name(all[next]) + ", selected")
        }
    }
}

struct EntryView: View {
    @EnvironmentObject var store: CaseStore
    @Environment(\.dismiss) private var dismiss
    @State var kind: Entry.Kind
    @State private var date = Date()
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(kind == .barrier ? "Record a Barrier" : "Add to History")
            Text(kind == .barrier ? "What stopped you or slowed you down?" : "What happened?")
            TextField("", text: $text, axis: .vertical)
                .lineLimit(4...8)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .accessibilityLabel(kind == .barrier ? "What stopped you or slowed you down?" : "What happened?")
            Picker("Type", selection: $kind) { ForEach(Entry.Kind.allCases) { Text($0.name).tag($0) } }
                .pickerStyle(.radioGroup)
                .arrowReachable(Entry.Kind.allCases, selection: $kind) { $0.name }
            DatePicker("When", selection: $date).datePickerStyle(.field)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).keyReachable { dismiss() }
                Button("Add", action: add).keyboardShortcut(.defaultAction).keyReachable(add)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { isFocused = true }
    }

    private func add() {
        store.updateCurrent {
            $0.history.append(Entry(date: date, kind: kind, text: text.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        dismiss()
        Announcer.say("Added to history")
    }
}

/// Shows text to read, or a draft to edit.
struct TextPanel: View {
    @EnvironmentObject var store: CaseStore
    @Environment(\.dismiss) private var dismiss
    let title: String
    let original: String
    /// Nil for a draft that can be edited.
    let page: Page?
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    private var canEdit: Bool { page == nil }
    private var text: String { canEdit ? draft : original }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(title)
            if canEdit {
                Text("This is a draft. Read it and change anything that isn't right before you send it.")
                TextEditor(text: $draft).font(.system(size: 16)).focused($isFocused).accessibilityLabel(title)
            } else {
                ReadingView(text: original, label: title)
            }
            HStack {
                ActionButton("Copy All") {
                    NSPasteboard.general.clearContents()
                    Announcer.say(NSPasteboard.general.setString(text, forType: .string) ? "Copied" : "Could not copy")
                }
                ActionButton("Save as Text…") { store.save(text, named: title, as: .plainText) }
                ActionButton("Save as HTML…") {
                    store.save((page ?? Page(title: title, text: text)).html, named: title, as: .html)
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).keyReachable { dismiss() }
            }
        }
        .padding(20)
        .frame(width: 640, height: 520)
        .onAppear { draft = original; isFocused = true }
    }
}

struct DetailsView: View {
    @EnvironmentObject var store: CaseStore

    var body: some View {
        Form {
            Section {
                TextField("First name", text: $store.details.firstName)
                TextField("Last name", text: $store.details.lastName)
                TextField("Date of birth, as forms want it", text: $store.details.birthDate)
                TextField("Phone", text: $store.details.phone)
                TextField("Email", text: $store.details.email)
                TextField("Street address", text: $store.details.street)
                TextField("City", text: $store.details.city)
                TextField("State or region", text: $store.details.state)
                TextField("ZIP or postcode", text: $store.details.postcode)
            } footer: {
                Text("Offered as answers when a form asks. Saved only on this Mac. "
                     + "Don't put Social Security, passport or bank numbers here.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 460)
        .navigationTitle("My Details")
    }
}
