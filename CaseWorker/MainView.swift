import SwiftUI

struct MainView: View {
    @EnvironmentObject var store: CaseStore

    var body: some View {
        NavigationSplitView {
            List(selection: $store.selection) {
                section("Open", store.cases.filter { !$0.isClosed })
                section("Closed", store.cases.filter(\.isClosed))
            }
            .accessibilityLabel("Cases")
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if let item = store.current {
                CaseView(item: item).id(item.id)
            } else {
                VStack(spacing: 14) {
                    Text("No case open").font(.title).accessibilityAddTraits(.isHeader)
                    Text("A case holds everything about one piece of paperwork.")
                    ActionButton("New Case…") { store.panel = .newCase }
                }
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .sheet(item: $store.panel, onDismiss: {
            // A new case opens with the keyboard on its title.
            if store.justCreated { store.justCreated = false; store.focusTitle = true }
        }) { panel in
            Group {
                switch panel {
                case .newCase: NewCaseView()
                case .addEntry(let kind): EntryView(kind: kind)
                case .questions(let form): QuestionsView(formID: form)
                case .page(let page): TextPanel(title: page.title, original: page.text, page: page)
                case .draft(let title, let text): TextPanel(title: title, original: text, page: nil)
                }
            }
            .environmentObject(store)
        }
        .alert("Case Worker", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.problem ?? "")
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [Case]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { item in
                    VStack(alignment: .leading) {
                        Text(item.shownTitle)
                        if !item.isClosed, let due = item.deadlineText() {
                            Text(due).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .tag(item.id)
                }
            }
        }
    }
}

struct CaseView: View {
    @EnvironmentObject var store: CaseStore
    let item: Case
    @State private var newStep = ""
    @State private var confirmDelete = false

    private func text(_ path: WritableKeyPath<Case, String>) -> Binding<String> {
        Binding(get: { item[keyPath: path] }, set: { new in store.update(item.id) { $0[keyPath: path] = new } })
    }

    var body: some View {
        FocusScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(item.shownTitle).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(item.isClosed ? "This case is closed." : item.nextStep.map { "Next: \($0)" } ?? "All steps are done.")

                Heading("About")
                titleField
                field("Goal", \.goal)
                field("Organization", \.organization)
                field("Reference number", \.reference)
                deadline

                Heading("Steps")
                ForEach(item.steps) { step in stepRow(step) }
                HStack {
                    TextField("New step", text: $newStep).accessibilityLabel("New step").onSubmit(addStep).followsFocus()
                    ActionButton("Add Step", action: addStep).disabled(newStep.isEmpty)
                }

                Heading("Forms")
                if item.forms.isEmpty { Text("No forms yet. Add a fillable PDF or a saved web page, and answer it one question at a time. Case Worker never sends a form. You send it yourself when it is ready.") }
                ForEach(item.forms) { form in formRow(form) }
                ActionButton("Add a Form…") { store.chooseForm() }

                Heading("History")
                if item.history.isEmpty { Text("Nothing yet. Record calls, letters and barriers here, so you have proof.") }
                ForEach(item.history.sorted { $0.date > $1.date }) { entry in
                    Text("\(entry.date.formatted(date: .abbreviated, time: .shortened)), \(entry.kind.name): \(entry.text)")
                        .textSelection(.enabled)
                }
                HStack {
                    ActionButton("Add to History…") { store.panel = .addEntry(.note) }
                    ActionButton("Record a Barrier…") { store.panel = .addEntry(.barrier) }
                    ActionButton("Draft a Complaint…") { store.draftComplaint() }
                }

                Heading("Finish")
                HStack {
                    ActionButton("Read Whole Case") { store.readCase() }
                    ActionButton(item.isClosed ? "Reopen Case" : "Close Case") { store.setClosed(!item.isClosed) }
                    ActionButton("Delete Case…") { confirmDelete = true }
                }
            }
            .padding(20)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog("Delete “\(item.shownTitle)”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.deleteCurrent() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes its history, its answers and its copies of the forms. Filled PDFs you saved elsewhere stay.")
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Title").accessibilityHidden(true)
            TextField("", text: text(\.title)).textFieldStyle(.roundedBorder).accessibilityLabel("Title")
                .followsFocus()
                .modifier(FocusForNewCase())
        }
    }

    private func field(_ label: String, _ path: WritableKeyPath<Case, String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).accessibilityHidden(true)
            TextField("", text: text(path)).textFieldStyle(.roundedBorder).accessibilityLabel(label).followsFocus()
        }
    }

    @ViewBuilder
    private var deadline: some View {
        let has = item.deadline != nil
        Toggle("Has a deadline", isOn: Binding(get: { has }, set: { store.setDeadline($0 ? Date() : nil) }))
            .keyReachable { store.setDeadline(has ? nil : Date()) }
        if let date = item.deadline {
            DatePicker("Deadline", selection: Binding(get: { date }, set: { store.setDeadline($0) }),
                       displayedComponents: .date)
                .datePickerStyle(.field)
                .followsFocus()
            Text((item.deadlineText() ?? "") + ". You are reminded a week before, a day before and on the day.")
        }
    }

    private func stepRow(_ step: Step) -> some View {
        func toggle() { change(step) { $0.isDone.toggle() } }
        func remove() {
            store.update(item.id) { $0.steps.removeAll { $0.id == step.id } }
            Announcer.say("Step deleted")
        }
        return Toggle(step.text, isOn: Binding(get: { step.isDone }, set: { _ in toggle() }))
            .keyReachable(toggle)
            // The Delete key types U+007F, which `.delete` alone does not match.
            .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7F}")]) { _ in remove(); return .handled }
            .accessibilityAction(named: "Delete step", remove)
            .contextMenu { Button("Delete Step", action: remove) }
            .help("Press Delete to remove this step")
    }

    private func change(_ step: Step, _ edit: (inout Step) -> Void) {
        store.update(item.id) { item in
            if let index = item.steps.firstIndex(where: { $0.id == step.id }) { edit(&item.steps[index]) }
        }
    }

    private func addStep() {
        let text = newStep.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        store.update(item.id) { $0.steps.append(Step(text: text)) }
        newStep = ""
        Announcer.say("Step added")
    }

    private func formRow(_ form: CaseForm) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(form.name).font(.headline).accessibilityAddTraits(.isHeader)
            HStack {
                ActionButton("Answer Questions") { store.panel = .questions(form.id) }
                    .accessibilityLabel("Answer questions for \(form.name)")
                ActionButton("Read Back") { store.readBack(form) }
                    .accessibilityLabel("Read back answers for \(form.name)")
                if form.isPDF {
                    ActionButton("Save Filled PDF…") { store.saveFilled(form) }
                        .accessibilityLabel("Save filled PDF of \(form.name)")
                }
                ActionButton("Save Answers as HTML…") { store.saveAnswers(form) }
                    .accessibilityLabel("Save answers for \(form.name) as HTML")
                ActionButton("Remove") { store.remove(form); Announcer.say("Form removed") }
                    .accessibilityLabel("Remove \(form.name)")
            }
        }
    }
}

/// Moves the keyboard to the title when a new case opens.
private struct FocusForNewCase: ViewModifier {
    @EnvironmentObject private var store: CaseStore
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content.focused($isFocused).onChange(of: store.focusTitle) { _, focus in
            if focus { store.focusTitle = false; isFocused = true }
        }
    }
}
