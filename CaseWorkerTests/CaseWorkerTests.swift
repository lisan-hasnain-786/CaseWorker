import PDFKit
import SwiftUI
import XCTest
@testable import CaseWorker

final class FormTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func field(_ name: String, _ type: PDFAnnotationWidgetSubtype, y: CGFloat, x: CGFloat = 200,
                       label: String? = nil) -> PDFAnnotation {
        let field = PDFAnnotation(bounds: CGRect(x: x, y: y, width: type == .button ? 16 : 200, height: 18),
                                  forType: .widget, withProperties: nil)
        field.widgetFieldType = type
        field.fieldName = name
        if let label { field.setValue(label, forAnnotationKey: .widgetTextLabelUI) }
        return field
    }

    /// A form with a labelled field, an unlabelled one, a checkbox, radio buttons and a menu.
    private func makeForm() throws -> URL {
        let page = PDFPage()
        page.addAnnotation(field("form1.Home_City[0]", .text, y: 600))
        page.addAnnotation(field("t1", .text, y: 700, label: "First name"))
        page.addAnnotation(field("t2", .text, y: 660, label: "Social Security number"))
        let check = field("agree", .button, y: 550, label: "I agree")
        check.widgetControlType = .checkBoxControl
        check.buttonWidgetStateString = "Yes"
        page.addAnnotation(check)
        for (index, value) in ["Mail", "Email"].enumerated() {
            let radio = field("contact", .button, y: 500, x: 200 + CGFloat(index) * 100, label: "Contact by")
            radio.widgetControlType = .radioButtonControl
            radio.buttonWidgetStateString = value
            page.addAnnotation(radio)
        }
        let menu = field("language", .choice, y: 450, label: "Language")
        menu.choices = ["English", "Urdu"]
        page.addAnnotation(menu)
        let document = PDFDocument()
        document.insert(page, at: 0)
        let url = folder.appendingPathComponent("form.pdf")
        XCTAssertTrue(document.write(to: url))
        return url
    }

    func testReadsQuestionsInPageOrder() throws {
        let questions = try PDFForm(url: makeForm()).questions
        XCTAssertEqual(questions.map(\.label),
                       ["First name", "Social Security number", "Home City", "I agree", "Contact by", "Language"])
        XCTAssertEqual(questions.map(\.isGuess), [false, false, true, false, false, false])
        XCTAssertEqual(questions[3].kind, .check)
    }

    func testFilledCopyHoldsEveryAnswer() throws {
        let form = try PDFForm(url: makeForm())
        let copy = folder.appendingPathComponent("filled.pdf")
        let answers = ["t1": "Sam", "agree": "Yes", "contact": "Email", "language": "Urdu"]
        try form.fill(answers, to: copy) // Throws if an answer is missing from the saved copy.
        let fields = try XCTUnwrap(PDFDocument(url: copy)?.page(at: 0)).annotations
        XCTAssertEqual(fields.first { $0.fieldName == "t1" }?.widgetStringValue, "Sam")
        XCTAssertEqual(fields.filter { $0.fieldName == "contact" && $0.buttonWidgetState == .onState }
            .map(\.buttonWidgetStateString), ["Email"])
    }

    func testAnswersOverSeveralLinesGoIn() throws {
        let page = PDFPage()
        let box = field("notes", .text, y: 600, label: "Notes")
        box.isMultiline = true
        page.addAnnotation(box)
        let document = PDFDocument()
        document.insert(page, at: 0)
        let url = folder.appendingPathComponent("notes.pdf")
        XCTAssertTrue(document.write(to: url))
        let copy = folder.appendingPathComponent("notes filled.pdf")
        try PDFForm(url: url).fill(["notes": "First line\nSecond line"], to: copy)
        let saved = try XCTUnwrap(PDFDocument(url: copy)?.page(at: 0)?.annotations.first?.widgetStringValue)
        XCTAssertEqual(PDFForm.lines(saved), "First line\nSecond line")
    }

    func testOnlyTheNewestDeadlineSetsReminders() {
        let item = UUID()
        let first = Reminders.begin(item), second = Reminders.begin(item)
        XCTAssertFalse(Reminders.isNewest(first, for: item))
        XCTAssertTrue(Reminders.isNewest(second, for: item))
    }

    func testACaseWithoutATitleStillHasAName() {
        XCTAssertEqual(Case(title: "  ").shownTitle, "Untitled case")
        XCTAssertEqual(Case(title: "Bus pass").shownTitle, "Bus pass")
    }

    func testPDFWithoutFieldsIsRefused() {
        let document = PDFDocument()
        document.insert(PDFPage(), at: 0)
        let url = folder.appendingPathComponent("scan.pdf")
        document.write(to: url)
        XCTAssertThrowsError(try PDFForm(url: url)) { XCTAssertEqual($0 as? FormError, .noFields) }
    }

    @MainActor func testSensitiveAnswersAreUsedButNeverSaved() async throws {
        let store = CaseStore(folder: folder.appendingPathComponent("store"))
        store.add(Case(title: "Renewal"))
        let form = try await store.addForm(from: makeForm())
        for question in form.questions {
            if question.id == "t1" { store.setAnswer("Sam", to: question, in: form.id) }
            if question.id == "t2" { store.setAnswer("000-11-2222", to: question, in: form.id) }
        }
        XCTAssertEqual(store.answers(for: form)["t2"], "000-11-2222")
        let saved = try String(contentsOf: store.folder.appendingPathComponent("cases.json"), encoding: .utf8)
        XCTAssertTrue(saved.contains("Sam"))
        XCTAssertFalse(saved.contains("2222"))

        let reopened = CaseStore(folder: store.folder)
        XCTAssertEqual(reopened.answers(for: form), ["t1": "Sam"])
    }

    @MainActor func testUnreadableCasesAreKept() throws {
        try Data("broken".utf8).write(to: folder.appendingPathComponent("cases.json"))
        let store = CaseStore(folder: folder)
        XCTAssertNotNil(store.problem)
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("unreadable") }
        XCTAssertEqual(kept.count, 1)
    }

    @MainActor func testDeletingACaseDeletesItsForms() async throws {
        let store = CaseStore(folder: folder.appendingPathComponent("store"))
        store.add(Case(title: "Claim"))
        let form = try await store.addForm(from: makeForm())
        store.deleteCurrent()
        XCTAssertTrue(store.cases.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url(of: form).path))
    }
}

final class WebPageTests: XCTestCase {
    @MainActor func testReadsAWebForm() async throws {
        let questions = try await HTMLForm.questions(html: """
        <form>
        <label for="a">First name</label><input id="a" name="fn" maxlength="20">
        <fieldset><legend>Spouse</legend><label>First name <input name="s"></label></fieldset>
        <fieldset><legend>Contact by</legend>
        <label><input type="radio" name="c" value="m">Mail</label>
        <label><input type="radio" name="c" value="e">Email</label></fieldset>
        <label>State <select name="st"><option value="">Choose</option><option>Illinois</option><option>Texas</option></select></label>
        <p>Your favorite color</p><input name="x9">
        <input type="checkbox" aria-label="I agree"><textarea title="Comments"></textarea>
        <label>Start date <input type="date"></label>
        <input type="hidden" name="token" value="secret"><input type="password" aria-label="Password">
        <input name="trap" style="display:none"><button>Send</button>
        </form>
        """)
        XCTAssertEqual(questions.map(\.label), [
            "First name", "Spouse: First name", "Contact by", "State", "Your favorite color", "I agree", "Comments",
            "Start date (year-month-day, like 2026-12-31)",
        ])
        XCTAssertEqual(questions.filter(\.isGuess).map(\.label), ["Your favorite color"])
        XCTAssertEqual(questions[0].kind, .text(multiline: false, maxLength: 20))
        XCTAssertEqual(questions[2].spoken("1"), "Email")
        guard case .choice(let states) = questions[3].kind else { return XCTFail("not a choice") }
        XCTAssertEqual(states.map(\.label), ["Illinois", "Texas"])
    }

    @MainActor func testPageScriptsDoNotRun() async throws {
        let questions = try await HTMLForm.questions(html: """
        <input aria-label="Real"><script>document.querySelector('input').setAttribute('aria-label', 'Changed')</script>
        """)
        XCTAssertEqual(questions.map(\.label), ["Real"])
    }

    @MainActor func testPageWithoutFieldsIsRefused() async {
        do {
            _ = try await HTMLForm.questions(html: "<p>Loading</p>")
            XCTFail("should throw")
        } catch { XCTAssertEqual(error as? FormError, .noWebFields) }
    }

    func testAnswersCannotAddMarkup() {
        let form = CaseForm(name: "A & B", fileName: "a.html", questions: [
            Question(id: "1", kind: .text(multiline: true, maxLength: 0), label: "<b>Name</b>", isGuess: false, page: 1),
            Question(id: "2", kind: .check, label: "Agree", isGuess: false, page: 1),
        ])
        let html = Writing.answers(to: form, ["1": "<script>alert(1)</script>\nline two"]).html
        XCTAssertFalse(html.contains("<script>"))
        XCTAssertTrue(html.contains("<h1>Answers for A &amp; B</h1>"))
        XCTAssertTrue(html.contains("<h2>&lt;b&gt;Name&lt;/b&gt;</h2>"))
        XCTAssertTrue(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;<br>\nline two"))
        XCTAssertTrue(html.contains("<p>Not answered</p>"))
        XCTAssertTrue(html.contains("<html lang=\"en\">"))
    }

    func testEditedTextKeepsItsLists() {
        XCTAssertEqual(Page(title: "t", text: "Hello\n\nThese:\n- one\n- two\nBye").blocks,
                       [.paragraph("Hello"), .paragraph("These:"), .list(["one", "two"]), .paragraph("Bye")])
    }
}

final class WordingTests: XCTestCase {
    func testSensitiveLabels() {
        for label in ["Social Security Number", "Your SSN", "Passport number", "Bank account number", "PIN"] {
            XCTAssertTrue(Sensitive.isSensitive(label), label)
        }
        for label in ["First name", "Shopping", "Opinion", "Date"] { XCTAssertFalse(Sensitive.isSensitive(label), label) }
    }

    func testDetailsAreNotOfferedForOtherPeople() {
        let me = MyDetails(firstName: "Sam", lastName: "Lee", email: "sam@example.com", city: "Austin")
        XCTAssertEqual(me.suggestion(for: "First name"), "Sam")
        XCTAssertEqual(me.suggestion(for: "Applicant's full name"), "Sam Lee")
        XCTAssertEqual(me.suggestion(for: "E-mail address"), "sam@example.com")
        XCTAssertNil(me.suggestion(for: "Spouse's first name"))
        XCTAssertNil(me.suggestion(for: "City of birth"))
        XCTAssertNil(me.suggestion(for: "Phone"))
    }

    func testDeadlines() throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 16)))
        func due(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: now)! }
        XCTAssertEqual(Case(title: "a", deadline: due(0)).deadlineText(now: now), "Due today")
        XCTAssertEqual(Case(title: "a", deadline: due(5)).deadlineText(now: now), "Due in 5 days")
        XCTAssertEqual(Case(title: "a", deadline: due(-2)).deadlineText(now: now), "2 days late")
        XCTAssertEqual(Reminders.dates(for: due(5), now: now).map { $0.days }, [1, 0])
        XCTAssertEqual(Reminders.dates(for: due(0), now: now).count, 0)
    }

    func testComplaintListsBarriersInOrder() throws {
        var item = Case(title: "Renewal", organization: "County Office", reference: "R-12")
        item.history = [Entry(date: Date(), kind: .barrier, text: "second"),
                        Entry(date: .distantPast, kind: .barrier, text: "first"),
                        Entry(kind: .call, text: "private call")]
        let letter = Writing.complaint(about: item, from: MyDetails(firstName: "Sam", lastName: "Lee"))
        XCTAssertTrue(letter.contains("County Office"))
        XCTAssertTrue(letter.contains("R-12"))
        XCTAssertFalse(letter.contains("private call"))
        let first = try XCTUnwrap(letter.range(of: ": first")), second = try XCTUnwrap(letter.range(of: ": second"))
        XCTAssertLessThan(first.lowerBound, second.lowerBound)
    }

    func testFieldNamesAreTidied() {
        XCTAssertEqual(PDFForm.tidy("form1.page1.First_Name[0]"), "First Name")
        XCTAssertEqual(PDFForm.tidy("dateOfBirth"), "date Of Birth")
    }

    /// The menu must be reachable whatever macOS's Keyboard navigation setting says.
    @MainActor
    func testAMenuTakesTheKeyboardAndReportsTheChoice() throws {
        var chosen = 1
        let view = NSHostingView(rootView: KeyPopUp("Size", selection: .init(get: { chosen }, set: { chosen = $0 }),
                                                    items: [(1, "One"), (2, "Two")]))
        view.frame = NSRect(x: 0, y: 0, width: 200, height: 40)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> KeyPopUpButton? { view as? KeyPopUpButton ?? view.subviews.lazy.compactMap(find).first }
        let button = try XCTUnwrap(find(view))
        XCTAssertTrue(button.canBecomeKeyView)
        XCTAssertEqual(button.accessibilityLabel(), "Size")
        XCTAssertEqual(button.titleOfSelectedItem, "One")
        button.selectItem(withTitle: "Two")
        button.sendAction(button.action, to: button.target)
        XCTAssertEqual(chosen, 2)
    }
}
