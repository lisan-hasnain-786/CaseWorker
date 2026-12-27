import Foundation
import PDFKit

struct Question: Identifiable, Equatable, Codable {
    struct Option: Equatable, Hashable, Codable { var value: String; var label: String }
    enum Kind: Equatable, Codable {
        case text(multiline: Bool, maxLength: Int)
        case check
        case choice([Option])
    }
    /// The field's name in the PDF, or its place in the web page.
    let id: String
    let kind: Kind
    let label: String
    /// The form gave no proper label, so this one came from nearby text or the field's name.
    let isGuess: Bool
    let page: Int

    var isSensitive: Bool { Sensitive.isSensitive(label) }

    func spoken(_ answer: String) -> String {
        if case .choice(let options) = kind { return options.first { $0.value == answer }?.label ?? answer }
        return answer
    }
}

enum FormError: LocalizedError, Equatable {
    case cannotOpen, locked, noFields, noWebFields, cannotSave
    case notFilled([String])

    var errorDescription: String? {
        switch self {
        case .cannotOpen: return "This form could not be opened."
        case .locked: return "This PDF is locked with a password. Ask for an unlocked copy."
        case .noFields:
            return "This PDF has no fields to fill in, so Case Worker can't ask its questions. "
                + "It may be a scan. Ask the office for a fillable or online version, and record it as a barrier."
        case .noWebFields:
            return "This page has no fields to answer. Many sites build their forms while the page loads, "
                + "so a saved copy can be empty. In Chrome, save the page as Webpage, Complete, and try again."
        case .cannotSave: return "The filled PDF could not be saved."
        case .notFilled(let labels):
            return "The PDF was saved, but these answers did not go in: " + labels.joined(separator: ", ")
                + ". Check the copy before you send it."
        }
    }
}

/// Reads the questions out of a fillable PDF and writes answers into a copy.
struct PDFForm {
    let url: URL
    let questions: [Question]

    init(url: URL) throws {
        let document = try Self.open(url)
        let questions = Self.read(document)
        guard !questions.isEmpty else { throw FormError.noFields }
        self.url = url
        self.questions = questions
    }

    private static func open(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw FormError.cannotOpen }
        guard !document.isLocked else { throw FormError.locked }
        return document
    }

    private static func fields(_ document: PDFDocument) -> [(page: Int, field: PDFAnnotation)] {
        (0..<document.pageCount).flatMap { index -> [(page: Int, field: PDFAnnotation)] in
            guard let page = document.page(at: index) else { return [] }
            return page.annotations.filter { $0.type == "Widget" && $0.fieldName?.isEmpty == false }
                .sorted {
                    // Reading order: down the page, then left to right along a line.
                    abs($0.bounds.midY - $1.bounds.midY) > 6
                        ? $0.bounds.midY > $1.bounds.midY : $0.bounds.minX < $1.bounds.minX
                }
                .map { (page: index, field: $0) }
        }
    }

    private static func read(_ document: PDFDocument) -> [Question] {
        let all = fields(document)
        var seen = Set<String>()
        return all.compactMap { page, field in
            guard let name = field.fieldName, !field.isReadOnly, seen.insert(name).inserted else { return nil }
            let kind: Question.Kind
            switch field.widgetFieldType {
            case .text:
                kind = .text(multiline: field.isMultiline, maxLength: field.maximumLength)
            case .choice:
                let values = field.values ?? field.choices ?? []
                let labels = field.choices ?? values
                kind = .choice(zip(values, labels).map { Question.Option(value: $0, label: $1) })
            case .button where field.widgetControlType == .checkBoxControl:
                kind = .check
            case .button where field.widgetControlType == .radioButtonControl:
                kind = .choice(all.filter { $0.field.fieldName == name }.map { _, button in
                    let value = button.buttonWidgetStateString
                    return Question.Option(value: value, label: text(near: button, sides: [.right]) ?? tidy(value))
                })
            default:
                return nil // Signatures and push buttons are for the person to deal with.
            }
            let given = (field.value(forAnnotationKey: .widgetTextLabelUI) as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !given.isEmpty { return Question(id: name, kind: kind, label: given, isGuess: false, page: page + 1) }
            let sides: [Side] = kind == .check ? [.right, .left, .above] : [.left, .above]
            return Question(id: name, kind: kind, label: text(near: field, sides: sides) ?? tidy(name),
                            isGuess: true, page: page + 1)
        }
    }

    private enum Side { case left, right, above }

    private static func text(near field: PDFAnnotation, sides: [Side]) -> String? {
        guard let page = field.page else { return nil }
        let box = field.bounds
        for side in sides {
            let area: CGRect
            switch side {
            case .left: area = CGRect(x: box.minX - 180, y: box.minY, width: 178, height: box.height)
            case .right: area = CGRect(x: box.maxX + 2, y: box.minY - 2, width: 220, height: box.height + 4)
            case .above: area = CGRect(x: box.minX - 2, y: box.maxY, width: max(box.width, 200), height: 16)
            }
            let text = page.selection(for: area)?.string?
                .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " :_.")) ?? ""
            if text.count > 1 { return String(text.prefix(200)) }
        }
        return nil
    }

    /// "form1.page1.First_Name[0]" becomes "First Name".
    static func tidy(_ name: String) -> String {
        var text = name.components(separatedBy: ".").last ?? name
        text = text.replacingOccurrences(of: "\\[\\d+\\]", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "([a-z])([A-Z0-9])", with: "$1 $2", options: .regularExpression)
        text = text.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? name : text
    }

    /// Saves a filled copy, then opens it again to make sure every answer went in.
    func fill(_ answers: [String: String], to destination: URL) throws {
        let document = try Self.open(url)
        for (_, field) in Self.fields(document) {
            guard let question = questions.first(where: { $0.id == field.fieldName }),
                  let answer = answers[question.id], !answer.isEmpty else { continue }
            if field.widgetFieldType == .button {
                let on = question.kind == .check ? answer == "Yes" : field.buttonWidgetStateString == answer
                field.buttonWidgetState = on ? .onState : .offState
            } else {
                field.widgetStringValue = answer
            }
        }
        guard document.write(to: destination) else { throw FormError.cannotSave }
        let lost = try missing(answers, in: destination)
        guard lost.isEmpty else { throw FormError.notFilled(lost) }
    }

    static func lines(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    private func missing(_ answers: [String: String], in saved: URL) throws -> [String] {
        let fields = Self.fields(try Self.open(saved)).map { $0.field }
        return questions.filter { question in
            guard let answer = answers[question.id], !answer.isEmpty else { return false }
            let mine = fields.filter { $0.fieldName == question.id }
            guard let first = mine.first else { return true }
            if first.widgetFieldType != .button { 
                // PDFs may hold line breaks as carriage returns. The answer is still all there.
                return Self.lines(first.widgetStringValue ?? "") != Self.lines(answer)
            }
            let on = mine.filter { $0.buttonWidgetState == .onState }
            if question.kind == .check { return on.isEmpty == (answer == "Yes") }
            return !on.contains { $0.buttonWidgetStateString == answer }
        }.map(\.label)
    }

}
