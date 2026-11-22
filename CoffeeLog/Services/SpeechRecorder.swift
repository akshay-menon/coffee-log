import AVFoundation
import Foundation
import Observation
import Speech
import UIKit

/// Hands microphone buffers to whichever recognition request is current. The audio tap runs on a
/// background thread while requests are swapped on the main thread, so access goes through a lock.
nonisolated final class RecognitionRequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func set(_ request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.withLock { self.request = request }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { request }?.append(buffer)
    }
}

/// Records from the microphone and transcribes live, on-device when the phone supports it.
///
/// Speech recognition ends a session by itself after a pause (or about a minute of audio). When that
/// happens while you're still recording, the text so far is kept and a new segment starts, so pauses
/// never wipe what you said. The screen is kept awake while recording so auto-lock can't cut it off.
@Observable
final class SpeechRecorder {
    private(set) var transcript = ""
    private(set) var isRecording = false
    private(set) var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let requestBox = RecognitionRequestBox()
    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Bumped for every new segment so late callbacks from old segments are ignored.
    private var segmentID = 0
    /// Text locked in from earlier segments (plus anything already written before recording).
    private var committed = ""
    /// Live text of the current segment.
    private var segment = ""
    private var isStopping = false
    private var silentSegments = 0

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

            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                errorMessage = "No microphone input is available. You can type your description instead."
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }
            audioEngine = engine
            Self.installTap(on: input, format: format, feeding: requestBox)
            engine.prepare()
            try engine.start()

            committed = existingText.trimmingCharacters(in: .whitespacesAndNewlines)
            segment = ""
            transcript = committed
            isStopping = false
            silentSegments = 0
            isRecording = true
            UIApplication.shared.isIdleTimerDisabled = true
            startSegment(with: recognizer)
        } catch {
            errorMessage = "Couldn't start recording: \(error.localizedDescription)"
            finish()
        }
    }

    /// Stops listening; the final words of the current segment arrive shortly after.
    func stop() {
        guard isRecording, !isStopping else { return }
        isStopping = true
        request?.endAudio()
        stopEngine()
        // The recognizer normally delivers a final result and we finish then.
        // Fall back to finishing ourselves in case it never does.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if self?.isRecording == true { self?.finish() }
        }
    }

    // MARK: - Segments

    private func startSegment(with recognizer: SFSpeechRecognizer) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.request = request
        requestBox.set(request)

        segmentID += 1
        let id = segmentID
        // Strong capture is fine: finish() drops the task, which releases this closure.
        task = Self.startTask(recognizer: recognizer, request: request) { text, isDone in
            Task { @MainActor in
                self.handle(text: text, isDone: isDone, segmentID: id)
            }
        }
    }

    private func handle(text: String?, isDone: Bool, segmentID id: Int) {
        guard id == segmentID, isRecording else { return }

        if let text, !text.isEmpty {
            // Some recognizers quietly restart after a pause: the partial result suddenly stops
            // building on what came before. Lock in the earlier words when that happens.
            let previous = segment.lowercased()
            if !previous.isEmpty,
               text.count < previous.count / 2,
               !text.lowercased().hasPrefix(String(previous.prefix(10))) {
                commitSegment()
            }
            segment = text
            silentSegments = 0
            updateTranscript()
        }

        guard isDone else { return }
        let heardSomething = !segment.isEmpty
        commitSegment()

        if isStopping {
            finish()
            return
        }
        // Still recording: the recognizer ended after a pause or time limit, so keep listening.
        silentSegments = heardSomething ? 0 : silentSegments + 1
        guard silentSegments < 20, let recognizer, audioEngine?.isRunning == true else {
            if silentSegments >= 20 { errorMessage = "Stopped listening after a long silence." }
            finish()
            return
        }
        startSegment(with: recognizer)
    }

    private func commitSegment() {
        let piece = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !piece.isEmpty {
            committed = committed.isEmpty ? piece : committed + " " + piece
        }
        segment = ""
        updateTranscript()
    }

    private func updateTranscript() {
        let live = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = [committed, live].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func stopEngine() {
        guard let engine = audioEngine else { return }
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        audioEngine = nil
    }

    private func finish() {
        commitSegment()
        stopEngine()
        requestBox.set(nil)
        task?.cancel()
        task = nil
        request = nil
        segmentID += 1
        isStopping = false
        isRecording = false
        UIApplication.shared.isIdleTimerDisabled = false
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
        feeding box: RecognitionRequestBox
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            box.append(buffer)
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
