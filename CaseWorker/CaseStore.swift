import AppKit
import UniformTypeIdentifiers

enum Panel: Identifiable, Equatable {
    case newCase
    case addEntry(Entry.Kind)
    case questions(UUID)
    case page(Page)
    case draft(title: String, text: String)

    var id: String {
        switch self {
        case .newCase: return "new"
        case .addEntry(let kind): return "entry \(kind.rawValue)"
        case .questions(let form): return "questions \(form)"
        case .page(let page): return "page \(page.title)"
        case .draft(let title, _): return "draft \(title)"
        }
    }
}

@MainActor
final class CaseStore: ObservableObject {
    @Published var cases: [Case] { didSet { if cases != oldValue { save(cases, as: "cases.json") } } }
    @Published var details: MyDetails { didSet { if details != oldValue { save(details, as: "details.json") } } }
    @Published var selection: UUID?
    @Published var panel: Panel?
    @Published var problem: String?
    /// Set while the New Case panel closes, then moves the keyboard to the new case's title.
    @Published var justCreated = false
    @Published var focusTitle = false
    /// Sensitive answers, by form. Gone when the app quits.
    private var privateAnswers: [UUID: [String: String]] = [:]

    let folder: URL

    init(folder: URL? = nil) {
        // The unit tests run inside the app and must not touch real cases.
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        self.folder = folder ?? (testing
            ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            : URL.applicationSupportDirectory.appendingPathComponent("Case Worker"))
        try? FileManager.default.createDirectory(at: self.folder.appendingPathComponent("Forms"),
                                                 withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        var problems: [String] = []
        cases = Self.load([Case].self, "cases.json", in: self.folder, &problems) ?? []
        details = Self.load(MyDetails.self, "details.json", in: self.folder, &problems) ?? MyDetails()
        selection = cases.first { !$0.isClosed }?.id
        problem = problems.first
    }

    // MARK: Files

    private static func load<T: Decodable>(_ type: T.Type, _ name: String, in folder: URL,
                                           _ problems: inout [String]) -> T? {
        let url = folder.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        // Keep what can't be read, instead of saving over it.
        let kept = folder.appendingPathComponent("unreadable \(Int(Date().timeIntervalSince1970)) \(name)")
        try? FileManager.default.moveItem(at: url, to: kept)
        problems.append("Your saved \(name == "cases.json" ? "cases" : "details") could not be read. "
                        + "The file was kept as \(kept.lastPathComponent) in \(folder.path).")
        return nil
    }

    private func save<T: Encodable>(_ value: T, as name: String) {
        let url = folder.appendingPathComponent(name)
        do {
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            problem = "Your changes could not be saved. \(error.localizedDescription)"
        }
    }

    // MARK: Cases

    var current: Case? { cases.first { $0.id == selection } }

    func update(_ id: UUID, _ change: (inout Case) -> Void) {
        guard let index = cases.firstIndex(where: { $0.id == id }) else { return }
        var item = cases[index]
        change(&item)
        cases[index] = item
    }

    func updateCurrent(_ change: (inout Case) -> Void) {
        if let selection { update(selection, change) }
    }

    func add(_ item: Case) {
        cases.insert(item, at: 0)
        selection = item.id
        Reminders.schedule(item)
    }

    func setDeadline(_ date: Date?) {
        updateCurrent { $0.deadline = date }
        if let current { Reminders.schedule(current) }
    }

    func setClosed(_ closed: Bool) {
        updateCurrent { $0.isClosed = closed }
        if let current { Reminders.schedule(current) }
    }

    func deleteCurrent() {
        guard let item = current else { return }
        for form in item.forms { deleteFile(form) }
        Reminders.cancel(item)
        cases.removeAll { $0.id == item.id }
        selection = cases.first { !$0.isClosed }?.id ?? cases.first?.id
    }

    // MARK: Forms

    func form(_ id: UUID) -> CaseForm? { cases.lazy.flatMap(\.forms).first { $0.id == id } }

    func url(of form: CaseForm) -> URL {
        folder.appendingPathComponent("Forms").appendingPathComponent(form.fileName)
    }

    /// Copies the form in, so the case still works if the original moves.
    @discardableResult
    func addForm(from source: URL) async throws -> CaseForm {
        guard let owner = selection else { throw FormError.cannotOpen }
        let isPDF = source.pathExtension.lowercased() == "pdf"
        let questions = isPDF ? try PDFForm(url: source).questions : try await HTMLForm.questions(in: source)
        let form = CaseForm(name: source.deletingPathExtension().lastPathComponent,
                            fileName: UUID().uuidString + (isPDF ? ".pdf" : ".html"), questions: questions)
        try FileManager.default.copyItem(at: source, to: url(of: form))
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url(of: form).path)
        update(owner) { $0.forms.append(form) }
        return form
    }

    func remove(_ form: CaseForm) {
        deleteFile(form)
        updateCurrent { $0.forms.removeAll { $0.id == form.id } }
    }

    private func deleteFile(_ form: CaseForm) {
        privateAnswers[form.id] = nil
        try? FileManager.default.removeItem(at: url(of: form))
    }

    func answers(for form: CaseForm) -> [String: String] {
        (self.form(form.id)?.answers ?? [:]).merging(privateAnswers[form.id] ?? [:]) { _, new in new }
    }

    func setAnswer(_ answer: String, to question: Question, in formID: UUID) {
        if question.isSensitive {
            privateAnswers[formID, default: [:]][question.id] = answer
            objectWillChange.send()
            return
        }
        guard let owner = cases.first(where: { $0.forms.contains { $0.id == formID } }) else { return }
        update(owner.id) { item in
            guard let index = item.forms.firstIndex(where: { $0.id == formID }) else { return }
            item.forms[index].answers[question.id] = answer
        }
    }

    // MARK: Actions with a file panel

    func chooseForm() {
        guard selection != nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .html]
        panel.message = "Choose a fillable PDF, or a web page you have saved"
        panel.prompt = "Add Form"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let form = try await addForm(from: url)
                let count = form.questions.count
                Announcer.say("Added \(form.name). It has \(count) \(count == 1 ? "question" : "questions").")
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    func saveFilled(_ form: CaseForm) {
        attempt {
            let pdf = try PDFForm(url: url(of: form))
            let given = answers(for: form)
            guard confirm(form, given), let url = ask(name: form.name + " filled", type: .pdf) else { return }
            try pdf.fill(given, to: url)
            note("Saved a filled copy of \(form.name).", in: form)
            Announcer.say("Saved. Every answer was checked in the saved copy.")
        }
    }

    func saveAnswers(_ form: CaseForm) {
        let given = answers(for: form)
        guard confirm(form, given) else { return }
        save(Writing.answers(to: form, given).html, named: "Answers for " + form.name, as: .html)
    }

    private func note(_ text: String, in form: CaseForm) {
        guard let owner = cases.first(where: { $0.forms.contains { $0.id == form.id } }) else { return }
        update(owner.id) { $0.history.append(Entry(kind: .note, text: text)) }
    }

    private func ask(name: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func confirm(_ form: CaseForm, _ given: [String: String]) -> Bool {
        let unanswered = form.questions.filter { (given[$0.id] ?? "").isEmpty }
        return unanswered.isEmpty || confirm(unanswered)
    }

    private func confirm(_ unanswered: [Question]) -> Bool {
        let alert = NSAlert()
        alert.messageText = unanswered.count == 1
            ? "1 question has no answer" : "\(unanswered.count) questions have no answer"
        let names = unanswered.prefix(8).map(\.label).joined(separator: "\n")
        alert.informativeText = names + (unanswered.count > 8 ? "\nand \(unanswered.count - 8) more" : "")
        alert.addButton(withTitle: "Save Anyway")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func save(_ text: String, named name: String, as type: UTType) {
        guard let url = ask(name: name, type: type) else { return }
        attempt {
            try text.write(to: url, atomically: true, encoding: .utf8)
            Announcer.say("Saved")
        }
    }

    func readBack(_ form: CaseForm) { panel = .page(Writing.answers(to: form, answers(for: form))) }

    func readCase() {
        if let current { panel = .page(Writing.summary(of: current)) }
    }

    func draftComplaint() {
        guard let current else { return }
        panel = .draft(title: "Complaint draft", text: Writing.complaint(about: current, from: details))
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }
}
