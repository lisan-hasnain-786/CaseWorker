import SwiftUI

@main
struct CaseWorkerApp: App {
    @StateObject private var store = CaseStore()

    var body: some Scene {
        Window("Case Worker", id: "main") {
            MainView().environmentObject(store)
        }
        .commands { CaseCommands(store: store) }

        Settings { DetailsView().environmentObject(store) }
    }
}

struct CaseCommands: Commands {
    @ObservedObject var store: CaseStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Case…") { store.panel = .newCase }.keyboardShortcut("n")
        }
        CommandGroup(replacing: .appSettings) {
            SettingsLink { Text("My Details…") }.keyboardShortcut(",")
        }
        CommandMenu("Case") {
            Group {
                Button("Read Whole Case") { store.readCase() }.keyboardShortcut("r")
                Divider()
                Button("Add to History…") { store.panel = .addEntry(.note) }.keyboardShortcut("l")
                Button("Record a Barrier…") { store.panel = .addEntry(.barrier) }.keyboardShortcut("b")
                Button("Draft a Complaint…") { store.draftComplaint() }.keyboardShortcut("d", modifiers: [.command, .shift])
                Divider()
                Button("Add a Form…") { store.chooseForm() }.keyboardShortcut("o")
            }
            .disabled(store.current == nil || store.panel != nil)
        }
    }
}
