import AVFoundation
import Foundation
import Speech

/// Something the microphone tap can push audio buffers into. The tap runs on a background thread.
nonisolated protocol AudioBufferSink: AnyObject, Sendable {
    func append(_ buffer: AVAudioPCMBuffer)
}

/// Live transcription with iOS 26's SpeechAnalyzer + SpeechTranscriber: Apple's newer on-device
/// long-form model (the one behind Notes and Voice Memos transcription). Noticeably more accurate
/// than SFSpeechRecognizer, and it handles pauses by itself.
final class ModernTranscription {
    /// Called with the full text so far (finalized + in-progress) whenever it changes.
    var onText: ((String) -> Void)?

    private let transcriber: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    private let analyzerFormat: AVAudioFormat
    private let inputStream: AsyncStream<AnalyzerInput>
    private let inputContinuation: AsyncStream<AnalyzerInput>.Continuation
    private var resultsTask: Task<Void, Never>?
    private var finalized = ""
    private var volatile = ""

    private init(transcriber: SpeechTranscriber, analyzer: SpeechAnalyzer, analyzerFormat: AVAudioFormat) {
        self.transcriber = transcriber
        self.analyzer = analyzer
        self.analyzerFormat = analyzerFormat
        (inputStream, inputContinuation) = AsyncStream<AnalyzerInput>.makeStream()
    }

    /// Returns nil when the new model can't be used here (unsupported device or language,
    /// or its on-device model couldn't be downloaded); the caller falls back to SFSpeechRecognizer.
    static func make(vocabulary: [String]) async -> ModernTranscription? {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current) else {
            return nil
        }
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )
        do {
            // First use downloads the language model (a one-time, system-managed download).
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
        } catch {
            return nil
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            return nil
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        // Bias recognition toward tasting vocabulary ("bergamot", not "bird gamut").
        let context = AnalysisContext()
        context.contextualStrings[.general] = vocabulary
        try? await analyzer.setContext(context)

        return ModernTranscription(transcriber: transcriber, analyzer: analyzer, analyzerFormat: format)
    }

    /// A sink that converts microphone audio to the analyzer's format and feeds it in.
    func makeSink(inputFormat: AVAudioFormat) -> AudioBufferSink {
        AnalyzerAudioSink(inputFormat: inputFormat, outputFormat: analyzerFormat, continuation: inputContinuation)
    }

    func start() async throws {
        let transcriber = transcriber
        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    self?.receive(String(result.text.characters), isFinal: result.isFinal)
                }
            } catch {
                // Ends when the analyzer finishes or is cancelled.
            }
        }
        try await analyzer.start(inputSequence: inputStream)
    }

    /// Stops taking audio and waits for the last words to be finalized.
    func finish() async {
        inputContinuation.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        await resultsTask?.value
    }

    func cancel() {
        inputContinuation.finish()
        resultsTask?.cancel()
        Task { [analyzer] in await analyzer.cancelAndFinishNow() }
    }

    private func receive(_ text: String, isFinal: Bool) {
        let piece = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isFinal {
            if !piece.isEmpty {
                finalized = finalized.isEmpty ? piece : finalized + " " + piece
            }
            volatile = ""
        } else {
            volatile = piece
        }
        onText?([finalized, volatile].filter { !$0.isEmpty }.joined(separator: " "))
    }
}

/// Converts microphone buffers to the analyzer's audio format and yields them to its input stream.
nonisolated final class AnalyzerAudioSink: AudioBufferSink, @unchecked Sendable {
    private let converter: AVAudioConverter?
    private let outputFormat: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation

    init(inputFormat: AVAudioFormat, outputFormat: AVAudioFormat, continuation: AsyncStream<AnalyzerInput>.Continuation) {
        self.outputFormat = outputFormat
        self.continuation = continuation
        converter = inputFormat == outputFormat ? nil : AVAudioConverter(from: inputFormat, to: outputFormat)
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = convert(buffer) else { return }
        continuation.yield(AnalyzerInput(buffer: converted))
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let converter else { return buffer }
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }
        var delivered = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if delivered {
                status.pointee = .noDataNow
                return nil
            }
            delivered = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil ? output : nil
    }
}
