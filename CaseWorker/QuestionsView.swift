import SwiftUI

/// Asks a form's questions one at a time.
struct QuestionsView: View {
    @EnvironmentObject var store: CaseStore
    @Environment(\.dismiss) private var dismiss
    let formID: UUID
    @State private var questions: [Question] = []
    @State private var index = 0
    @State private var answer = ""
    @State private var failure: String?
    @FocusState private var isFocused: Bool

    private var question: Question? { questions.indices.contains(index) ? questions[index] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let failure {
                Heading("This form can't be opened")
                Text(failure)
            } else if let question {
                Heading("Question \(index + 1) of \(questions.count)")
                Text(question.label).font(.title3)
                if question.isGuess {
                    Text("The form doesn't label this question properly, so this wording is a guess.")
                }
                if question.isSensitive { Text("This answer won't be saved in the case. It's forgotten when you quit.") }
                input(question).id(question.id)
                if let suggestion = store.details.suggestion(for: question.label), suggestion != answer, isText(question) {
                    ActionButton("Use \(suggestion)") { answer = suggestion; isFocused = true }
                        .keyboardShortcut("d")
                        .help("Command D")
                }
            }
            Spacer()
            HStack {
                Button("Previous") { move(-1) }.keyboardShortcut("[").keyReachable { move(-1) }.disabled(index == 0 || question == nil)
                Spacer()
                Button("Save and Close") { keep(); dismiss() }.keyboardShortcut(.cancelAction).keyReachable { keep(); dismiss() }
                Button(index == questions.count - 1 ? "Finish" : "Next") { move(1) }
                    .keyboardShortcut(.defaultAction)
                    .keyReachable { move(1) }
                    .disabled(question == nil)
            }
        }
        .padding(20)
        .frame(width: 600, height: 420)
        .onAppear(perform: load)
    }

    private func isText(_ question: Question) -> Bool {
        if case .text = question.kind { return true }
        return false
    }

    private func label(_ question: Question) -> String {
        var parts = ["Question \(index + 1) of \(questions.count)", question.label]
        if question.isGuess { parts.append("Label is a guess") }
        if question.isSensitive { parts.append("Not saved") }
        return parts.joined(separator: ". ")
    }

    @ViewBuilder
    private func input(_ question: Question) -> some View {
        switch question.kind {
        case .text(let multiline, let limit):
            TextField("", text: $answer, axis: multiline ? .vertical : .horizontal)
                .lineLimit(multiline ? 4...8 : 1...1)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .focused($isFocused)
                .accessibilityLabel(label(question))
                .onChange(of: answer) { _, new in
                    guard limit > 0, new.count > limit else { return }
                    answer = String(new.prefix(limit))
                    Announcer.say("This field holds \(limit) characters")
                }
        case .check:
            choices(question, [.init(value: "Yes", label: "Yes"), .init(value: "No", label: "No")])
        case .choice(let options):
            choices(question, options)
        }
    }

    private func choices(_ question: Question, _ options: [Question.Option]) -> some View {
        Picker(label(question), selection: $answer) {
            ForEach(options, id: \.self) { Text($0.label).tag($0.value) }
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        .arrowReachable(options.map(\.value), selection: $answer) { question.spoken($0) }
        .focused($isFocused)
        .accessibilityLabel(label(question))
    }

    private func load() {
        guard let form = store.form(formID) else { failure = "The form is no longer in this case."; return }
        questions = form.questions
        let answers = store.answers(for: form)
        // Carry on from the first question without an answer.
        index = questions.firstIndex { (answers[$0.id] ?? "").isEmpty } ?? 0
        show()
    }

    private func show() {
        guard let question, let form = store.form(formID) else { return }
        answer = store.answers(for: form)[question.id] ?? ""
        isFocused = false
        DispatchQueue.main.async { isFocused = true }
    }

    private func keep() {
        if let question { store.setAnswer(answer, to: question, in: formID) }
    }

    private func move(_ step: Int) {
        keep()
        guard questions.indices.contains(index + step) else {
            dismiss()
            Announcer.say("That was the last question. Read your answers back, then save them.")
            return
        }
        index += step
        show()
    }
}
