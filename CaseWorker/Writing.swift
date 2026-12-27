import Foundation

/// Plain text made from a case.
enum Writing {
    private static func day(_ date: Date) -> String { date.formatted(date: .long, time: .omitted) }

    static func summary(of item: Case) -> Page {
        var about: [String] = []
        if !item.goal.isEmpty { about.append("Goal: \(item.goal)") }
        if !item.organization.isEmpty { about.append("With: \(item.organization)") }
        if !item.reference.isEmpty { about.append("Reference: \(item.reference)") }
        if let deadline = item.deadline { about.append("Deadline: \(day(deadline)). \(item.deadlineText() ?? "")") }
        let history = item.history.sorted { $0.date > $1.date }
            .map { "\(day($0.date)), \($0.kind.name): \($0.text)" }
        return Page(title: item.shownTitle, blocks: (about.isEmpty ? [] : [.list(about)]) + [
            .heading("Steps"),
            item.steps.isEmpty ? .paragraph("None") : .list(item.steps.map { ($0.isDone ? "Done: " : "To do: ") + $0.text }),
            .heading("Forms"), item.forms.isEmpty ? .paragraph("None") : .list(item.forms.map(\.name)),
            .heading("History, newest first"), history.isEmpty ? .paragraph("Nothing yet") : .list(history),
        ])
    }

    /// Each question is a heading, so a screen reader can jump from one to the next.
    static func answers(to form: CaseForm, _ answers: [String: String]) -> Page {
        Page(title: "Answers for \(form.name)", blocks: form.questions.flatMap { question -> [Page.Block] in
            let answer = answers[question.id] ?? ""
            return [.heading(question.label), .paragraph(answer.isEmpty ? "Not answered" : question.spoken(answer))]
        })
    }

    static func complaint(about item: Case, from details: MyDetails, now: Date = Date()) -> String {
        let name = details.fullName.isEmpty ? "[Your name]" : details.fullName
        let contact = [details.email, details.phone].filter { !$0.isEmpty }.joined(separator: ", ")
        let barriers = item.barriers.sorted { $0.date < $1.date }.map { "- \(day($0.date)): \($0.text)" }
        var lines = [day(now), "", item.organization.isEmpty ? "[Organization]" : item.organization, ""]
        lines.append("Subject: Accessibility barriers" + (item.reference.isEmpty ? "" : ", reference \(item.reference)"))
        lines += ["", "To whom it may concern,", ""]
        lines.append("I am blind or have low vision and use assistive technology. I have been trying to complete this with you: "
                     + (item.goal.isEmpty ? item.shownTitle : item.goal) + ".")
        lines += ["", "These barriers stopped me or slowed me down:", ""]
        lines += barriers.isEmpty ? ["- [Describe what happened]"] : barriers
        lines += ["", "Please:", "", "- give me an accessible way to complete this",
                  "- tell me who is responsible for fixing these barriers, and by when"]
        if let deadline = item.deadline {
            lines.append("- confirm in writing that I will not lose out if these barriers make me miss the deadline of \(day(deadline))")
        }
        lines += ["", "Please reply in writing, in a format I can read with a screen reader."]
        lines += ["", "Sincerely,", name]
        if !contact.isEmpty { lines.append(contact) }
        return lines.joined(separator: "\n")
    }
}
