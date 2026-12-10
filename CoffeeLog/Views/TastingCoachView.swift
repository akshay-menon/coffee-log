import SwiftData
import SwiftUI

/// A calm, card-based guided tasting: one focused prompt at a time, answered by tapping
/// an option, speaking, or typing. "Use these notes" hands the notes, summary, and transcript back.
struct TastingCoachView: View {
    struct Result {
        var notes: [String]
        var summary: String
        var transcript: Data?
    }

    let onFinish: (Result) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: TastingCoachSession
    @State private var recorder = SpeechRecorder()
    @State private var input = ""
    @State private var hasKey = APIKeyStore.current != nil
    @State private var showingSettings = false
    @State private var showingTranscript = false
    @State private var optionTapCount = 0
    @FocusState private var inputFocused: Bool

    init(context: CoachContext, onFinish: @escaping (Result) -> Void) {
        self.onFinish = onFinish
        _session = State(initialValue: TastingCoachSession(context: context))
    }

    private var questionNumber: Int {
        session.lines.filter { $0.role == .coach }.count
    }

    private var currentPrompt: CoachLine? {
        session.lines.last { $0.role == .coach }
    }

    private var lastAnswer: CoachLine? {
        session.lines.last { $0.role == .taster }
    }

    var body: some View {
        NavigationStack {
            Group {
                if hasKey {
                    guidedStage
                } else {
                    ContentUnavailableView {
                        Label("Add your API key", systemImage: "key")
                    } description: {
                        Text("Guided tasting uses your Anthropic API key. Add it in Settings to get started.")
                    } actions: {
                        Button("Open Settings") { showingSettings = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Guided tasting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if session.lines.count > 1 {
                        Button("History", systemImage: "text.alignleft") {
                            showingTranscript = true
                        }
                        .accessibilityLabel("View tasting transcript")
                    }
                    if !session.notes.isEmpty && !session.isDone {
                        Button("Finish") { Task { await session.finish() } }
                            .disabled(session.isThinking)
                    }
                }
            }
            .sheet(isPresented: $showingSettings, onDismiss: {
                hasKey = APIKeyStore.current != nil
                if hasKey { Task { await session.start() } }
            }) {
                SettingsView()
            }
            .sheet(isPresented: $showingTranscript) {
                TranscriptSheet(lines: session.lines)
            }
        }
        .task { if hasKey { await session.start() } }
        .onChange(of: recorder.transcript) { _, text in
            if recorder.isRecording { input = text }
        }
        .onChange(of: recorder.isRecording) { wasRecording, isRecording in
            if wasRecording && !isRecording {
                input = recorder.transcript
                send(input)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { recorder.stop() }
        }
        .onDisappear { recorder.cancel() }
        .sensoryFeedback(.impact(weight: .light), trigger: optionTapCount)
    }

    // MARK: - Stage

    private var guidedStage: some View {
        VStack(spacing: 0) {
            if !session.notes.isEmpty && !session.isDone {
                foundNotesBar
                Divider()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if session.isDone {
                        doneView
                    } else {
                        activePromptView
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)

            if !session.isDone {
                Divider()
                inputBar
            }
        }
    }

    private var foundNotesBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Notes so far")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            NoteChips(notes: session.notes)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground).opacity(0.6))
    }

    @ViewBuilder
    private var activePromptView: some View {
        if questionNumber > 0 {
            HStack(spacing: 8) {
                Text("Step \(questionNumber)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ProgressView(value: min(Double(questionNumber) / 8.0, 1.0))
                    .tint(Color.accentColor)
                    .frame(maxWidth: 100)
                Spacer()
            }
        }

        if let lastAnswer, session.isThinking || currentPrompt != nil {
            Text("You: “\(lastAnswer.text)”")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }

        if session.isThinking {
            VStack(alignment: .leading, spacing: 12) {
                ProgressView()
                Text(questionNumber == 0 ? "Starting your tasting…" : "Preparing next prompt…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .transition(.opacity)
        } else if let prompt = currentPrompt {
            Text(prompt.text)
                .font(.title3.weight(.medium))
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                .id(prompt.id)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        }

        if let error = session.errorMessage {
            VStack(alignment: .leading, spacing: 10) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Try again", systemImage: "arrow.clockwise") {
                    Task { await session.retry() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }

        if !session.options.isEmpty && !session.isThinking && !recorder.isRecording {
            VStack(spacing: 10) {
                ForEach(session.options, id: \.self) { option in
                    Button {
                        optionTapCount += 1
                        send(option)
                    } label: {
                        HStack {
                            Text(option)
                                .font(.body.weight(.medium))
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .transition(.opacity)
        }
    }

    private var doneView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tasting complete")
                    .font(.title2.weight(.semibold))
                if let closing = currentPrompt {
                    Text(closing.text)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !session.notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notes you found")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    NoteChips(notes: session.notes)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            }

            if !session.summary.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your description")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(session.summary)
                        .font(.body)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            }

            Button {
                onFinish(.init(notes: session.notes, summary: session.summary, transcript: session.transcriptData))
                dismiss()
            } label: {
                Label("Use these notes", systemImage: "checkmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    // MARK: - Input bar

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                TextField(
                    recorder.isRecording ? "Listening…" : "Or describe in your own words",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .focused($inputFocused)
                .disabled(recorder.isRecording)
                .onSubmit { send(input) }

                if input.trimmingCharacters(in: .whitespaces).isEmpty || recorder.isRecording {
                    Button(action: toggleRecording) {
                        Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(recorder.isRecording ? Color.red : Color.accentColor)
                    .clipShape(Circle())
                    .disabled(recorder.isPreparing || recorder.isFinishing)
                    .accessibilityLabel(recorder.isRecording ? "Stop and send" : "Answer by voice")
                } else {
                    Button { send(input) } label: {
                        Image(systemName: "arrow.up")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(Circle())
                    .accessibilityLabel("Send")
                }
            }
            .disabled(session.isThinking || !session.hasStarted)

            if let error = recorder.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stop()
        } else {
            inputFocused = false
            input = ""
            Task { await recorder.start(appendingTo: "", vocabulary: TastingNoteParser.speechVocabulary) }
        }
    }

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        input = ""
        inputFocused = false
        withAnimation(.snappy) {
            // Animation wraps state updates inside session.answer via observation
        }
        Task { await session.answer(trimmed) }
    }
}

private struct TranscriptSheet: View {
    let lines: [CoachLine]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(lines) { line in
                VStack(alignment: .leading, spacing: 4) {
                    Text(line.role == .coach ? "Guide" : "You")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(line.role == .coach ? Color.secondary : Color.accentColor)
                    Text(line.text)
                        .font(.subheadline)
                }
                .padding(.vertical, 2)
            }
            .navigationTitle("Tasting transcript")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    TastingCoachView(
        context: CoachContext(
            itemDetails: SampleData.coffee.detailsDescription(includingRoasterNotes: false),
            vocabulary: FlavorWheel.categories.map { ($0.name, $0.notes) }
        )
    ) { _ in }
    .modelContainer(SampleData.container)
}
