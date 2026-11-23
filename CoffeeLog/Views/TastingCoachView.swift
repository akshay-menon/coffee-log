import SwiftData
import SwiftUI

/// A guided tasting with Claude: it asks one question at a time and you answer by tapping,
/// speaking or typing. "Use these notes" hands the notes, a summary and the transcript back.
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
    @FocusState private var inputFocused: Bool

    init(context: CoachContext, onFinish: @escaping (Result) -> Void) {
        self.onFinish = onFinish
        _session = State(initialValue: TastingCoachSession(context: context))
    }

    var body: some View {
        NavigationStack {
            Group {
                if hasKey {
                    conversation
                } else {
                    ContentUnavailableView {
                        Label("Add your API key", systemImage: "key")
                    } description: {
                        Text("The tasting coach uses Claude. Add your Anthropic API key in Settings to use it.")
                    } actions: {
                        Button("Open Settings") { showingSettings = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Taste with Claude")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if !session.notes.isEmpty && !session.isDone {
                    ToolbarItem(placement: .confirmationAction) {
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
        }
        .task { if hasKey { await session.start() } }
        .onChange(of: recorder.transcript) { _, text in
            if recorder.isRecording { input = text }
        }
        .onChange(of: recorder.isRecording) { wasRecording, isRecording in
            // Finishing a spoken answer sends it.
            if wasRecording && !isRecording {
                input = recorder.transcript
                send(input)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { recorder.stop() }
        }
        .onDisappear { recorder.cancel() }
    }

    // MARK: - Conversation

    private var conversation: some View {
        VStack(spacing: 0) {
            if !session.notes.isEmpty {
                foundNotes
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(session.lines) { line in
                            bubble(line).id(line.id)
                        }
                        if session.isThinking {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(session.hasStarted && session.lines.isEmpty ? "Getting started…" : "Thinking…")
                                    .font(.subheadline)
                                    .foregroundStyle(Color(.secondaryLabel))
                            }
                            .id("thinking")
                        }
                        if let error = session.errorMessage {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(error)
                                    .font(.subheadline)
                                    .foregroundStyle(Color(.secondaryLabel))
                                Button("Try again", systemImage: "arrow.clockwise") {
                                    Task { await session.retry() }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .id("error")
                        }
                        if session.isDone {
                            doneCard.id("done")
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: session.lines.count) { scrollToEnd(proxy) }
                .onChange(of: session.isThinking) { scrollToEnd(proxy) }
                .onChange(of: session.isDone) { scrollToEnd(proxy) }
            }
            if !session.isDone {
                Divider()
                answerArea
            }
        }
    }

    private var foundNotes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Found so far")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(.secondaryLabel))
            NoteChips(notes: session.notes)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func bubble(_ line: CoachLine) -> some View {
        switch line.role {
        case .coach:
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 2)
                Text(line.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .taster:
            HStack {
                Spacer(minLength: 48)
                Text(line.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private var doneCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !session.summary.isEmpty {
                Text(session.summary)
                    .font(.subheadline)
                    .foregroundStyle(Color(.secondaryLabel))
            }
            Button {
                onFinish(.init(notes: session.notes, summary: session.summary, transcript: session.transcriptData))
                dismiss()
            } label: {
                Label("Use these notes", systemImage: "checkmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Answering

    private var answerArea: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !session.options.isEmpty && !recorder.isRecording {
                FlowLayout(spacing: 8) {
                    ForEach(session.options, id: \.self) { option in
                        Button(option) { send(option) }
                            .buttonStyle(.bordered)
                    }
                }
                .disabled(session.isThinking)
            }
            HStack(spacing: 10) {
                TextField(recorder.isRecording ? "Listening…" : "Or say it in your own words", text: $input, axis: .vertical)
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
                    .disabled(recorder.isPreparing || recorder.isFinishing)
                    .accessibilityLabel(recorder.isRecording ? "Stop and send" : "Answer by voice")
                } else {
                    Button { send(input) } label: {
                        Image(systemName: "arrow.up")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Send")
                }
            }
            .disabled(session.isThinking || !session.hasStarted)
            if let error = recorder.errorMessage {
                Text(error).font(.caption).foregroundStyle(Color(.secondaryLabel))
            }
        }
        .padding()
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
        Task { await session.answer(trimmed) }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        withAnimation {
            if session.isDone {
                proxy.scrollTo("done", anchor: .bottom)
            } else if session.isThinking {
                proxy.scrollTo("thinking", anchor: .bottom)
            } else if let last = session.lines.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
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
