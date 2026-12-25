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
    /// False while the cup is cooling, before the first question.
    @State private var isTasting = false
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
                if hasKey && !isTasting {
                    coolingStage
                } else if hasKey {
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
            }) {
                SettingsView()
            }
            .sheet(isPresented: $showingTranscript) {
                TranscriptSheet(lines: session.lines)
            }
        }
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

    /// Before the first question. No timer: they start when the cup feels right.
    private var coolingStage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "cup.and.heat.waves.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text("Let your coffee cool for a few minutes")
                    .font(.title2.weight(.semibold))
                    .fontDesign(.serif)
                Text("Flavors are easier to pick out when it's warm rather than hot. Smell it while you wait: aroma is where we'll begin.")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Spacer()
            Button {
                withAnimation(.snappy) { isTasting = true }
                Task { await session.start() }
            } label: {
                Text("It's cool enough, let's taste")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(24)
    }

    private var guidedStage: some View {
        VStack(spacing: 0) {
            if !session.notes.isEmpty && !session.isDone {
                foundNotesBar
                Divider()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if session.isDone {
                        doneView
                    } else {
                        activePromptView
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)

            if !session.isDone {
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
                ProgressView(value: min(Double(questionNumber) / 10.0, 1.0))
                    .tint(Color.accentColor)
                    .frame(maxWidth: 70)
                Spacer()
                if !session.path.isEmpty && !session.isThinking {
                    Text(session.path.joined(separator: " › "))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1)
                        .accessibilityLabel("On the flavor wheel: \(session.path.joined(separator: ", "))")
                }
            }
        }

        // Only while waiting: once the next question is up, the options need the room (History has the rest).
        if let lastAnswer, session.isThinking {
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
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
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
            VStack(spacing: 8) {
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
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 10) {
                    ForEach(["Not sure", "None of these"], id: \.self) { answer in
                        Button {
                            optionTapCount += 1
                            send(answer)
                        } label: {
                            Text(answer)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, minHeight: 28)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                    }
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

    /// One rounded bar with the mic (or send) button inside it, like a message field.
    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(
                    recorder.isRecording ? "Listening…" : "Or describe in your own words",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .focused($inputFocused)
                .disabled(recorder.isRecording)
                .onSubmit { send(input) }
                .padding(.vertical, 5)

                if input.trimmingCharacters(in: .whitespaces).isEmpty || recorder.isRecording {
                    barButton(
                        recorder.isRecording ? "stop.fill" : "mic.fill",
                        label: recorder.isRecording ? "Stop and send" : "Answer by voice",
                        color: recorder.isRecording ? .red : .accentColor,
                        action: toggleRecording
                    )
                    .disabled(recorder.isPreparing || recorder.isFinishing)
                } else {
                    barButton("arrow.up", label: "Send", color: .accentColor) { send(input) }
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(inputFocused ? Color.accentColor.opacity(0.7) : Color(.separator), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 24))
            .onTapGesture { inputFocused = true }
            .disabled(session.isThinking || !session.hasStarted)

            if let error = recorder.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func barButton(
        _ symbol: String, label: String, color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(color, in: Circle())
                .contentShape(Circle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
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
            wheel: CoffeeTastersWheel.categories,
            vocabulary: FlavorWheel.categories.map { ($0.name, $0.notes) }
        )
    ) { _ in }
    .modelContainer(SampleData.container)
}
