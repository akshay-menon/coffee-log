import SwiftUI
import UIKit

/// The "What do you taste?" flow. Default: tap the big mic button, describe the cup out loud,
/// and the notes fill in automatically. Typing and the flavor wheel are manual fallbacks.
///
/// Used inside a Form/List section; each part is its own row.
struct VoiceNotesInput: View {
    @Binding var description: String
    @Binding var notes: [String]
    /// When set, offers "Guide me with Claude", a step-by-step tasting with the coach.
    var coachContext: CoachContext? = nil
    var coachTranscript: Binding<Data?> = .constant(nil)

    @Environment(\.scenePhase) private var scenePhase
    @State private var recorder = SpeechRecorder()
    @State private var isParsing = false
    @State private var lastParsed = ""
    @State private var status: String?
    @State private var isTyping = false
    @State private var showingWheel = false
    @State private var showingCoach = false
    @FocusState private var isEditing: Bool

    private var trimmed: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        recordRow
        if recorder.isRecording || !description.isEmpty || isTyping {
            descriptionRow
        }
        if !notes.isEmpty {
            notesRow
        }
        manualRow
    }

    // MARK: - Rows

    private var recordRow: some View {
        VStack(spacing: 10) {
            Button(action: toggleRecording) {
                HStack(spacing: 10) {
                    Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        .font(.title3)
                        .symbolEffect(.pulse, isActive: recorder.isRecording)
                    Text(recordTitle)
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(recorder.isRecording ? Color.red : Color.accentColor)
            .disabled(isParsing || recorder.isPreparing || recorder.isFinishing)

            Text(recordHint)
                .font(.caption)
                .foregroundStyle(Color(.secondaryLabel))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if let coachContext {
                Button {
                    showingCoach = true
                } label: {
                    Label("Not sure? Let Claude guide you", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .disabled(recorder.isRecording || isParsing)
                .fullScreenCover(isPresented: $showingCoach) {
                    TastingCoachView(context: coachContext, onFinish: applyCoachResult)
                }
            }
        }
        .padding(.vertical, 6)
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
                        .foregroundStyle(Color(.secondaryLabel))
                }
            } else if !recorder.isRecording, !trimmed.isEmpty, trimmed != lastParsed {
                Button("Find notes in description", systemImage: "sparkles") {
                    isEditing = false
                    Task { await parse() }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            } else if let message = recorder.errorMessage ?? status {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color(.secondaryLabel))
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
                    Label("Your notes", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    Spacer()
                    Text("Edit")
                        .font(.subheadline)
                        .foregroundStyle(Color.accentColor)
                }
                NoteChips(notes: notes)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var manualRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Or add notes yourself")
                .font(.caption)
                .foregroundStyle(Color(.secondaryLabel))
            HStack(spacing: 10) {
                if !isTyping && description.isEmpty {
                    Button("Type it", systemImage: "keyboard") {
                        isTyping = true
                    }
                }
                Button("Flavor wheel", systemImage: "circle.grid.cross") {
                    showingWheel = true
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(recorder.isRecording)
        }
        .padding(.vertical, 2)
        .sheet(isPresented: $showingWheel) {
            NotePickerView(title: "Flavor wheel", selection: $notes)
        }
    }

    // MARK: - Text

    private var recordTitle: String {
        if recorder.isFinishing { return "Finishing…" }
        if recorder.isRecording { return "Listening… tap to finish" }
        if recorder.isPreparing { return "Getting ready…" }
        return description.isEmpty ? "Tap to describe what you taste" : "Tap to add more"
    }

    private var recordHint: String {
        if recorder.isRecording { return "Talk naturally. Pauses are fine." }
        if recorder.isPreparing { return "The first time, the speech model may take a moment to download." }
        if notes.isEmpty { return "Say what it reminds you of, e.g. “juicy, like blueberries, with a black tea finish”. Your notes fill in automatically." }
        return "Describe more and any new notes are added."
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
        status = added.isEmpty ? nil : "Added \(added.joined(separator: ", ")) from your tasting with Claude."
    }

    private func parse() async {
        let text = trimmed
        guard !text.isEmpty else { return }
        isParsing = true
        defer { isParsing = false }
        let result = await TastingNoteParser.notes(from: text)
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
