import AVFoundation
import Foundation
import Observation
import Speech
import UIKit

/// Hands microphone buffers to whichever legacy recognition request is current. The audio tap runs
/// on a background thread while requests are swapped on the main thread, so access goes through a lock.
nonisolated final class RecognitionRequestBox: AudioBufferSink, @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func set(_ request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.withLock { self.request = request }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { request }?.append(buffer)
    }
}

/// Records from the microphone and transcribes live, on-device.
///
/// Prefers iOS 26's SpeechAnalyzer (`ModernTranscription`), which is much more accurate. Falls back
/// to SFSpeechRecognizer when that isn't available. The legacy recognizer ends its session by itself
/// after a pause; when that happens the text so far is kept and a new segment starts. Both paths get
/// a tasting vocabulary list so flavor words are recognized. The screen stays awake while recording.
@Observable
final class SpeechRecorder {
    private(set) var transcript = ""
    private(set) var isRecording = false
    /// True while getting ready to record (e.g. downloading the speech model on first use).
    private(set) var isPreparing = false
    /// True between tapping stop and the final words being transcribed.
    var isFinishing: Bool { isRecording && isStopping }
    private(set) var errorMessage: String?

    @ObservationIgnored private lazy var recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var audioEngine: AVAudioEngine?
    private(set) var isStopping = false
    /// Text that was already in the description before this recording started.
    private var prefix = ""
    private var vocabulary: [String] = []

    // New-model path.
    private var modern: ModernTranscription?

    // Legacy-path state.
    private let requestBox = RecognitionRequestBox()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Bumped for every new segment so late callbacks from old segments are ignored.
    private var segmentID = 0
    /// Text locked in from earlier segments (including `prefix`).
    private var committed = ""
    /// Live text of the current segment.
    private var segment = ""
    private var silentSegments = 0

    /// Starts recording. New speech is appended to `existingText`.
    func start(appendingTo existingText: String, vocabulary: [String] = []) async {
        guard !isRecording, !isPreparing else { return }
        errorMessage = nil
        isPreparing = true
        defer { isPreparing = false }

        guard await Self.requestSpeechAuthorization() == .authorized else {
            errorMessage = "Allow speech recognition for Coffee Log in Settings to describe notes by voice."
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "Allow microphone access for Coffee Log in Settings to describe notes by voice."
            return
        }

        self.vocabulary = vocabulary
        let modern = await ModernTranscription.make(vocabulary: vocabulary)
        if modern == nil, recognizer?.isAvailable != true {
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

            prefix = existingText.trimmingCharacters(in: .whitespacesAndNewlines)
            committed = prefix
            segment = ""
            transcript = prefix
            isStopping = false
            silentSegments = 0

            let sink: AudioBufferSink = modern?.makeSink(inputFormat: format) ?? requestBox
            Self.installTap(on: input, format: format, feeding: sink)
            engine.prepare()
            try engine.start()
            audioEngine = engine

            if let modern {
                self.modern = modern
                modern.onText = { [weak self] text in
                    guard let self else { return }
                    self.transcript = [self.prefix, text].filter { !$0.isEmpty }.joined(separator: " ")
                }
                try await modern.start()
            } else if let recognizer {
                startSegment(with: recognizer)
            }

            isRecording = true
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            errorMessage = "Couldn't start recording: \(error.localizedDescription)"
            finish()
        }
    }

    /// Stops listening; the final words arrive shortly after.
    func stop() {
        guard isRecording, !isStopping else { return }
        isStopping = true

        Task { @MainActor [weak self] in
            // Keep listening briefly so the last word isn't clipped by the tap.
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, self.isRecording else { return }
            self.stopEngine()
            if let modern = self.modern {
                await modern.finish()
                self.finish()
            } else {
                self.request?.endAudio()
            }
        }
        // Fall back to finishing ourselves in case final results never arrive.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if self?.isRecording == true { self?.finish() }
        }
    }

    /// Stops immediately without waiting for trailing words (e.g. the app is leaving the screen).
    func cancel() {
        guard isRecording else { return }
        isStopping = false
        finish()
    }

    // MARK: - Legacy SFSpeechRecognizer segments

    private func startSegment(with recognizer: SFSpeechRecognizer) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.contextualStrings = Array(vocabulary.prefix(100))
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
        guard id == segmentID, isRecording || isStopping else { return }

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
            updateLegacyTranscript()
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
        updateLegacyTranscript()
    }

    private func updateLegacyTranscript() {
        let live = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = [committed, live].filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: - Teardown

    private func stopEngine() {
        guard let engine = audioEngine else { return }
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        audioEngine = nil
    }

    private func finish() {
        // Safe to call more than once (normal finish plus the timeout fallback).
        if modern == nil { commitSegment() }
        stopEngine()
        modern?.onText = nil
        if !isStopping { modern?.cancel() }
        modern = nil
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
        feeding sink: AudioBufferSink
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            sink.append(buffer)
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
