import Foundation
import FoundationModels
import UIKit
import Vision

/// Details read off a coffee bag label. Empty strings / nil mean "not found on the label".
struct ScannedLabel {
    var name = ""
    var roaster = ""
    var origin = ""
    var region = ""
    var producer = ""
    var variety = ""
    var altitude = ""
    var process: ProcessMethod?
    var roastLevel: RoastLevel?
    var roastDate: Date?
    var tastingNotes: [String] = []
}

enum LabelScanError: LocalizedError {
    case noText
    case modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .noText:
            "Couldn't find any text in that photo. Try again closer to the label, in good light."
        case .modelUnavailable(let message):
            message
        }
    }
}

/// Structured output the on-device model fills in from the label text.
@Generable
struct BagLabelFields {
    @Guide(description: "The coffee's name as printed, usually a farm, lot, or blend name. Not the roaster's name.")
    var name: String
    @Guide(description: "The roastery or company that roasted and sells the coffee.")
    var roaster: String
    @Guide(description: "Country of origin, e.g. Ethiopia, Colombia, Kenya.")
    var country: String
    @Guide(description: "Region within the country, e.g. Guji, Huila, Nyeri.")
    var region: String
    @Guide(description: "Producer, farm, washing station, or cooperative.")
    var producer: String
    @Guide(description: "Coffee variety or varieties, e.g. Heirloom, Caturra, Gesha, SL28.")
    var variety: String
    @Guide(description: "Growing altitude as printed, e.g. 1,800 masl or 1700-1900m.")
    var altitude: String
    @Guide(description: "Processing method as printed, e.g. washed, natural, honey, anaerobic.")
    var process: String
    @Guide(description: "Roast level as printed, e.g. light, medium, dark, filter, espresso.")
    var roastLevel: String
    @Guide(description: "Roast date in YYYY-MM-DD format.")
    var roastDate: String
    @Guide(description: "Tasting notes printed on the bag, each a short flavor such as Blueberry or Milk chocolate.")
    var tastingNotes: [String]
}

struct LabelScanResult {
    var label: ScannedLabel
    /// False when the rule-based fallback was used instead of Apple Intelligence.
    var usedAppleIntelligence: Bool
    /// Why Apple Intelligence wasn't used, if we know.
    var fallbackReason: String?
}

enum LabelScanner {
    /// Reads the label in `image`: Apple Intelligence when available, otherwise a rule-based parser.
    static func scan(_ image: UIImage) async throws -> LabelScanResult {
        let lines = try await recognizeLines(in: image)
        guard !lines.isEmpty else { throw LabelScanError.noText }
        let text = lines.map(\.text).joined(separator: "\n")
        do {
            let fields = try await extractFields(from: text)
            return LabelScanResult(label: map(fields), usedAppleIntelligence: true)
        } catch {
            let reason = (error as? LabelScanError)?.errorDescription
            return LabelScanResult(label: BasicLabelParser.parse(lines), usedAppleIntelligence: false, fallbackReason: reason)
        }
    }

    // MARK: - Step 1: text recognition (Vision)

    static func recognizeLines(in image: UIImage) async throws -> [RecognizedLine] {
        guard let cgImage = image.cgImage else { return [] }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: cgImage)
        return observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string,
                  !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return RecognizedLine(text: text, height: Double(observation.boundingBox.height))
        }
    }

    // MARK: - Step 2: field extraction (on-device Foundation Models)

    static func extractFields(from text: String) async throws -> BagLabelFields {
        let model = SystemLanguageModel.default
        if case .unavailable(let reason) = model.availability {
            throw LabelScanError.modelUnavailable(message(for: reason))
        }
        let session = LanguageModelSession(instructions: """
            You read text scanned from the label of a bag of specialty coffee and pull out its details. \
            Only use information that appears in the text. If a detail isn't there, leave that field \
            as an empty string (or an empty list). Never guess or invent details.
            """)
        let response = try await session.respond(
            to: "Text scanned from the coffee bag label:\n\n\(text)",
            generating: BagLabelFields.self
        )
        return response.content
    }

    private static func message(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .appleIntelligenceNotEnabled:
            "Turn on Apple Intelligence in Settings for more accurate auto-fill."
        case .modelNotReady:
            "Apple Intelligence is still getting ready; scan again later for more accurate auto-fill."
        case .deviceNotEligible:
            "This device doesn't support Apple Intelligence."
        @unknown default:
            "Apple Intelligence isn't available right now."
        }
    }

    // MARK: - Step 3: map loose model output onto the app's types

    private static func map(_ fields: BagLabelFields) -> ScannedLabel {
        var label = ScannedLabel()
        label.name = clean(fields.name)
        label.roaster = clean(fields.roaster)
        label.origin = clean(fields.country)
        label.region = clean(fields.region)
        label.producer = clean(fields.producer)
        label.variety = clean(fields.variety)
        label.altitude = clean(fields.altitude)
        label.process = processMethod(from: fields.process)
        label.roastLevel = roastLevel(from: fields.roastLevel)
        label.roastDate = roastDate(from: fields.roastDate)
        label.tastingNotes = notes(from: fields.tastingNotes)
        return label
    }

    /// Treats model filler like "N/A" or "unknown" as empty.
    private static func clean(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholders = ["n/a", "na", "none", "unknown", "not specified", "not stated", "-"]
        return placeholders.contains(trimmed.lowercased()) ? "" : trimmed
    }

    static func processMethod(from text: String) -> ProcessMethod? {
        let value = clean(text).lowercased()
        guard !value.isEmpty else { return nil }
        if value.contains("anaerobic") || value.contains("carbonic") { return .anaerobic }
        if value.contains("honey") || value.contains("pulped natural") { return .honey }
        if value.contains("natural") || value.contains("dry") { return .natural }
        if value.contains("wash") || value.contains("wet") { return .washed }
        return .other
    }

    static func roastLevel(from text: String) -> RoastLevel? {
        let value = clean(text).lowercased().replacingOccurrences(of: "-", with: " ")
        guard !value.isEmpty else { return nil }
        if value.contains("medium light") || value.contains("light medium") { return .mediumLight }
        if value.contains("medium dark") { return .mediumDark }
        if value.contains("light") || value.contains("filter") || value.contains("omni") { return .light }
        if value.contains("dark") || value.contains("espresso") { return .dark }
        if value.contains("medium") { return .medium }
        return nil
    }

    private static func roastDate(from text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: clean(text)), date <= .now else { return nil }
        return date
    }

    /// Uses the flavor wheel's spelling when a note matches it, drops duplicates.
    private static func notes(from raw: [String]) -> [String] {
        var result: [String] = []
        for note in raw.flatMap({ NoteText.split($0) }) {
            let trimmed = clean(note)
            guard !trimmed.isEmpty, trimmed.count <= 30 else { continue }
            let canonical = FlavorWheel.canonical(trimmed)
            if !result.contains(where: { $0.caseInsensitiveCompare(canonical) == .orderedSame }) {
                result.append(canonical)
            }
        }
        return Array(result.prefix(8))
    }
}
