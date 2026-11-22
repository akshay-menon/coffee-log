import SwiftUI
import UIKit

/// Primary way to capture tasting notes: describe the cup out loud (or type),
/// and the description is turned into flavor notes that are added to `notes`.
struct VoiceNotesInput: View {
    @Binding var description: String
    @Binding var notes: [String]

    @State private var recorder = SpeechRecorder()
    @State private var isParsing = false
    @State private var lastParsed = ""
    @State private var status: String?
    @State private var isTyping = false
    @FocusState private var isEditing: Bool

    private var trimmed: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggleRecording) {
                HStack(spacing: 14) {
                    Image(systemName: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(recorder.isRecording ? Color.red : Color.accentColor)
                        .symbolEffect(.pulse, isActive: recorder.isRecording)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titleText)
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                        Text(subtitleText)
                            .font(.caption)
                            .foregroundStyle(Color(.secondaryLabel))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isParsing)

            if recorder.isRecording || !description.isEmpty || isTyping {
                TextField("Describe what you taste", text: $description, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($isEditing)
                    .disabled(recorder.isRecording)
                    .onAppear { if isTyping { isEditing = true } }
            } else {
                Button("Or type it instead") { isTyping = true }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
            }

            if isParsing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Finding notes…").font(.caption).foregroundStyle(Color(.secondaryLabel))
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
        .padding(.vertical, 4)
        .onChange(of: recorder.transcript) { _, text in
            if recorder.isRecording { description = text }
        }
        .onChange(of: recorder.isRecording) { wasRecording, isRecording in
            if wasRecording && !isRecording {
                description = recorder.transcript
                Task { await parse() }
            }
        }
        .onAppear { lastParsed = trimmed }
        .onDisappear { recorder.stop() }
    }

    private var titleText: String {
        if recorder.isRecording { return "Listening… tap to finish" }
        return description.isEmpty ? "Describe what you taste" : "Add to your description"
    }

    private var subtitleText: String {
        recorder.isRecording
            ? "Say whatever comes to mind"
            : "e.g. “juicy, like blueberries, with a black tea finish”"
    }

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stop()
        } else {
            isEditing = false
            status = nil
            Task { await recorder.start(appendingTo: description) }
        }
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
            status = "Didn't catch any flavors. Try naming what it reminds you of, or pick from the flavor wheel below."
        } else if added.isEmpty {
            status = "Those notes are already in your list."
        } else {
            status = "Added \(added.joined(separator: ", "))."
        }
    }
}
