# Case Worker

Case Worker keeps everything about one piece of paperwork in one place: a benefits renewal, a visa, an insurance claim. It asks a form's questions one at a time, reads your answers back, and keeps track of the deadline, the steps and what was said. It is made for VoiceOver and the keyboard first.

Everything stays on your Mac. There is no account, no AI and no tracking. Case Worker does not connect to the internet, and it never sends or submits anything for you.

Needs macOS 14 or later.

## Install

1. Download `CaseWorker.dmg` from the [latest release](https://github.com/lisan-hasnain-786/CaseWorker/releases/latest).
2. Open it and copy CaseWorker to your Applications folder.
3. Open Case Worker. macOS blocks it the first time, because it is not notarized by Apple. Close that message.
4. Open System Settings, go to Privacy & Security, and find the message about Case Worker. Choose Open Anyway and confirm.

After that it opens normally. You may need to choose Open Anyway again when you install a new version.

## What a case holds

- **About:** the goal, who it is with, the reference number and the deadline. You are reminded a week before, a day before and on the day.
- **Steps:** a starting list for renewals, applications, claims and appeals. Add your own, tick them off, or press Delete to remove one. The steps are general, so check the rules with the office.
- **Forms:** fillable PDFs and saved web pages you have added.
- **History:** dated calls, letters, emails, visits, notes and accessibility barriers.

## Answer a form

There is no Submit button. Case Worker gets your answers ready, and you send the form yourself.

1. Press Command O and choose a fillable PDF, or a web page saved as an HTML file.
2. Choose Answer Questions. Type an answer and press Return for the next question. Command Left Bracket goes back.
3. If a question matches something in My Details (Command Comma), Command D uses it.
4. Choose Read Back to hear every question and answer.
5. For a PDF, choose Save Filled PDF. Case Worker opens the saved copy again and checks that every answer went in.
6. For any form, choose Save Answers as HTML. Every question is a heading, so you can move through it quickly.

A web form can only be sent from its own website. Case Worker does not fill in or send the website's form. It gets your answers ready, so you can copy them across. Some sites build their forms while the page loads, so a saved page may have no questions in it.

If the form does not label a question properly, Case Worker uses nearby text and tells you it is a guess. Signatures are left for you. Scanned PDFs have no fields, so they can't be filled in.

Answers to questions about Social Security, passport, tax, bank and card numbers are never saved in the case. They are forgotten when you quit, so save your answers first. Filled PDFs and saved answers do contain them, so keep those files safe. Case Worker recognises these questions by their wording, so it can miss one with an unclear label.

## Accessibility barriers

Press Command B to record what stopped you. Command Shift D drafts a complaint that lists every barrier by date. Read it and change what isn't right before you send it. It is not legal advice.

## Shortcuts

- Command N: new case
- Command R: read the whole case as text
- Command L: add to the history
- Command B: record a barrier
- Command Shift D: draft a complaint
- Command O: add a form
- Command Comma: My Details

## Build

Open `CaseWorker.xcodeproj` in Xcode 16 or later. The CaseWorker scheme runs the app and its tests, Install puts it in Applications, and Make DMG writes `dist/CaseWorker.dmg`.
