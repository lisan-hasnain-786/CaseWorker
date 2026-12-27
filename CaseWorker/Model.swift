import Foundation

struct Case: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var goal = ""
    var organization = ""
    var reference = ""
    var deadline: Date?
    var isClosed = false
    var steps: [Step] = []
    var history: [Entry] = []
    var forms: [CaseForm] = []

    /// Every list and heading needs words to read, also while the title is empty.
    var shownTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled case" : title
    }

    var barriers: [Entry] { history.filter { $0.kind == .barrier } }

    var nextStep: String? { steps.first { !$0.isDone }?.text }

    func deadlineText(now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard let deadline else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: deadline)).day ?? 0
        switch days {
        case 0: return "Due today"
        case 1: return "Due tomorrow"
        case 2...: return "Due in \(days) days"
        case -1: return "1 day late"
        default: return "\(-days) days late"
        }
    }
}

struct Step: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var isDone = false
}

struct Entry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case note, call, letter, email, visit, barrier
        var id: String { rawValue }
        var name: String {
            switch self {
            case .note: return "Note"
            case .call: return "Phone call"
            case .letter: return "Letter"
            case .email: return "Email"
            case .visit: return "Visit"
            case .barrier: return "Accessibility barrier"
            }
        }
    }
    var id = UUID()
    var date = Date()
    var kind: Kind
    var text: String
}

struct CaseForm: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// The copied form, inside the app's own folder.
    var fileName: String
    var questions: [Question]
    /// Answers by field name. Sensitive answers are never put here.
    var answers: [String: String] = [:]

    var isPDF: Bool { fileName.hasSuffix(".pdf") }
}

enum CaseType: String, CaseIterable, Identifiable {
    case renewal = "Renewal"
    case application = "Application"
    case claim = "Claim or refund"
    case appeal = "Appeal"
    case other = "Something else"
    var id: String { rawValue }

    /// General steps only. The rules differ by office, so the first is always to check them.
    var steps: [Step] {
        let texts: [String]
        switch self {
        case .renewal:
            texts = ["Find out the renewal deadline and enter it here", "Get the renewal form",
                     "Gather the documents they ask for", "Fill in the form", "Check the form and sign it",
                     "Send it and keep proof", "Confirm they received it"]
        case .application:
            texts = ["Check who can apply and the deadline", "Get the application form",
                     "Gather the documents they ask for", "Fill in the form", "Check the form and sign it",
                     "Send it and keep proof", "Confirm they received it"]
        case .claim:
            texts = ["Check the time limit for claiming", "Gather receipts and records", "Get the claim form",
                     "Fill in the form", "Check the form and sign it", "Send it and keep proof",
                     "Follow up if you hear nothing"]
        case .appeal:
            texts = ["Find the appeal deadline in the decision letter and enter it here",
                     "Write down why the decision is wrong", "Gather evidence", "Get the appeal form",
                     "Fill in the form", "Check the form and sign it", "Send it and keep proof",
                     "Confirm they received it"]
        case .other:
            texts = ["Find out what they need and by when"]
        }
        return texts.map { Step(text: $0) }
    }
}
