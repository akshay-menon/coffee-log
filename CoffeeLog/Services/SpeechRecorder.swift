import AVFoundation
import Foundation
import Observation
import Speech

/// Records from the microphone and transcribes live, on-device when the phone supports it.
@Observable
final class SpeechRecorder {
    private(set) var transcript = ""
    private(set) var isRecording = false
    private(set) var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    /// Created per recording, after the audio session is configured.
    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    /// Starts recording. New speech is appended to `existingText`.
    func start(appendingTo existingText: String) async {
        guard !isRecording else { return }
        errorMessage = nil

        guard await Self.requestSpeechAuthorization() == .authorized else {
            errorMessage = "Allow speech recognition for Coffee Log in Settings to describe notes by voice."
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "Allow microphone access for Coffee Log in Settings to describe notes by voice."
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognition isn't available right now. You can type your description instead."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            self.request = request

            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                errorMessage = "No microphone input is available. You can type your description instead."
                finish()
                return
            }
            audioEngine = engine
            Self.installTap(on: input, format: format, feeding: request)
            engine.prepare()
            try engine.start()

            let prefix = existingText.trimmingCharacters(in: .whitespacesAndNewlines)
            transcript = prefix
            // Strong capture is fine: finish() drops the task, which releases this closure.
            task = Self.startTask(recognizer: recognizer, request: request) { text, isDone in
                Task { @MainActor in
                    if let text {
                        self.transcript = prefix.isEmpty ? text : prefix + " " + text
                    }
                    if isDone { self.finish() }
                }
            }
            isRecording = true
        } catch {
            errorMessage = "Couldn't start recording: \(error.localizedDescription)"
            finish()
        }
    }

    /// Stops listening; the final transcript arrives shortly after.
    func stop() {
        guard isRecording else { return }
        request?.endAudio()
        stopEngine()
        // The recognition task delivers its final result and then calls finish().
        // Fall back to finishing ourselves in case it never does.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            self?.finish()
        }
    }

    private func stopEngine() {
        guard let engine = audioEngine else { return }
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        audioEngine = nil
    }

    private func finish() {
        stopEngine()
        task?.cancel()
        task = nil
        request = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Callbacks that run off the main thread

    // These are `nonisolated` so their closures aren't treated as main-actor code;
    // the audio tap and recognition callbacks fire on background threads.

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    nonisolated private static func installTap(
        on input: AVAudioInputNode,
        format: AVAudioFormat,
        feeding request: SFSpeechAudioBufferRecognitionRequest
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func startTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onUpdate: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            onUpdate(result?.bestTranscription.formattedString, error != nil || (result?.isFinal ?? false))
        }
    }
}
