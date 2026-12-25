import SwiftUI
import UIKit

/// Start a guided tasting or capture notes directly by voice, text or flavor wheel.
struct VoiceNotesInput: View {
    @Binding var description: String
    @Binding var notes: [String]
    let coachContext: () -> CoachContext
    var coachTranscript: Binding<Data?> = .constant(nil)

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.bagPrint) private var style
    @Environment(\.scenePhase) private var scenePhase
    @State private var recorder = SpeechRecorder()
    @State private var parsingText: String?
    private var isParsing: Bool { parsingText != nil }
    @State private var lastParsed = ""
    @State private var status: String?
    @State private var isTyping = false
    @State private var showingWheel = false
    @State private var showingCoach = false
    @FocusState private var isEditing: Bool

    private var trimmed: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What do you taste?")
                .font(.title2.bold()).tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
            Button { showingCoach = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "cup.and.saucer.fill")
                    Text("Guided tasting")
                    Spacer()
                    Image(systemName: "arrow.right")
                }
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(.black)
                .background(style.color)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Guided tasting")
            .disabled(recorder.isRecording || recorder.isPreparing || recorder.isFinishing || isParsing)
            inputActions
            if recorder.isRecording || recorder.isPreparing || recorder.isFinishing {
                Text(recordHint).font(.footnote)
            }
            if recorder.isRecording || !description.isEmpty || isTyping {
                descriptionRow
            } else if let error = recorder.errorMessage {
                Text(error).font(.footnote)
            }
            if !notes.isEmpty { notesRow }
        }
        .sheet(isPresented: $showingWheel) {
            NotePickerView(title: "Flavor wheel", selection: $notes)
                .printTheme(style)
        }
        .fullScreenCover(isPresented: $showingCoach) {
            TastingCoachView(context: coachContext(), onFinish: applyCoachResult)
                .printTheme(style)
        }
        .onChange(of: recorder.transcript) { _, text in
            if recorder.isRecording { description = text }
        }
        .onChange(of: recorder.isRecording) { wasRecording, isRecording in
            if wasRecording && !isRecording {
                description = recorder.transcript
                Task { await parse() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { recorder.stop() }
        }
        .onAppear { lastParsed = trimmed }
        .onDisappear { recorder.cancel() }
    }

    private var inputActions: some View {
        let layout = type >= .xxLarge
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Button(action: toggleRecording) {
                inputLabel(recordTitle, icon: recorder.isRecording ? "stop.fill" : "mic")
                    .symbolEffect(.pulse, isActive: recorder.isRecording)
            }
            .accessibilityHint("Speak to fill in notes automatically")
            .disabled(isParsing || recorder.isPreparing || recorder.isFinishing)

            Button {
                if isTyping || !description.isEmpty {
                    isEditing = true
                } else {
                    isTyping = true
                }
            } label: {
                inputLabel("Type it", icon: "keyboard")
            }
            .disabled(recorder.isRecording)

            Button { showingWheel = true } label: {
                inputLabel("Flavor wheel", icon: "circle.grid.cross")
            }
            .disabled(recorder.isRecording)
        }
        .buttonStyle(.plain)
    }

    private func inputLabel(_ title: String, icon: String) -> some View {
        let layout = type >= .xxLarge
            ? AnyLayout(HStackLayout(spacing: 10))
            : AnyLayout(VStackLayout(spacing: 6))
        return layout {
            Image(systemName: icon).font(.title3).accessibilityHidden(true)
            Text(title).font(.footnote.weight(.medium))
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(Rectangle())
    }

    private var descriptionRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            if recorder.isRecording {
                Text(description.isEmpty ? "Listening…" : description)
                    .foregroundStyle(description.isEmpty ? Color(.secondaryLabel) : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Describe what you taste", text: $description, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($isEditing)
                    .onAppear { if isTyping { isEditing = true } }
                    .onChange(of: isEditing) { wasEditing, editing in
                        // Finishing typing fills in notes, just like finishing a voice note.
                        if wasEditing && !editing && trimmed != lastParsed && !trimmed.isEmpty {
                            Task { await parse() }
                        }
                    }
            }

            if isParsing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Finding notes…")
                        .font(.caption)
                        .foregroundStyle(Color.secondaryInk)
                }
            } else if !recorder.isRecording, !trimmed.isEmpty, trimmed != lastParsed {
                Button("Extract notes", systemImage: "tag") {
                    isEditing = false
                    Task { await parse() }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            } else if let message = recorder.errorMessage ?? status {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.secondaryInk)
            }
        }
        .padding(.vertical, 2)
    }

    private var notesRow: some View {
        Button {
            showingWheel = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Your notes")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    Spacer()
                    Text("Edit")
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                }
                NoteChips(notes: notes)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Text

    private var recordTitle: String {
        if recorder.isFinishing { return "Finishing…" }
        if recorder.isRecording { return "Stop recording" }
        if recorder.isPreparing { return "Getting ready…" }
        return "Voice notes"
    }

    private var recordHint: String {
        if recorder.isRecording { return "Talk naturally. Pauses are fine." }
        if recorder.isPreparing { return "The first time, the speech model may take a moment to download." }
        return "Finishing transcription…"
    }

    // MARK: - Actions

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stop()
        } else {
            isEditing = false
            status = nil
            Task {
                await recorder.start(appendingTo: description, vocabulary: TastingNoteParser.speechVocabulary)
            }
        }
    }

    private func applyCoachResult(_ result: TastingCoachView.Result) {
        let added = result.notes.filter { note in
            !notes.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
        }
        withAnimation {
            notes.append(contentsOf: added)
            let summary = result.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            if !summary.isEmpty {
                description = trimmed.isEmpty ? summary : trimmed + "\n\n" + summary
                lastParsed = description.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        coachTranscript.wrappedValue = result.transcript
        status = added.isEmpty ? nil : "Added \(added.joined(separator: ", ")) from your guided tasting."
    }

    private func parse() async {
        let text = trimmed
        // Tapping Extract also ends editing. Both events can request the same parse.
        guard !text.isEmpty, text != lastParsed, parsingText != text else { return }
        parsingText = text
        defer { if parsingText == text { parsingText = nil } }
        let result = await TastingNoteParser.notes(from: text)
        guard parsingText == text, trimmed == text else { return }
        lastParsed = text
        let added = result.notes.filter { note in
            !notes.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
        }
        withAnimation { notes.append(contentsOf: added) }
        if result.notes.isEmpty {
            status = "Didn't catch any flavors. Try naming what it reminds you of, or use the flavor wheel."
        } else if added.isEmpty {
            status = "No new notes. They're already in your list."
        } else {
            status = "Added \(added.joined(separator: ", "))."
        }
    }
}
