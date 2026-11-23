import Foundation

/// One line of text recognized on the label. `height` is relative (0–1) to the image height,
/// so bigger type on the bag has a bigger value.
struct RecognizedLine {
    let text: String
    let height: Double
}

/// Rule-based fallback for when Apple Intelligence isn't available or fails.
/// Understands "Key: value" lines, known origin countries, tasting-note lines and dates.
enum BasicLabelParser {
    static func parse(_ lines: [RecognizedLine]) -> ScannedLabel {
        var label = ScannedLabel()
        var used = Set<Int>()

        // 1. "Key: value" lines.
        for (index, line) in lines.enumerated() {
            guard let (key, value) = keyValue(line.text) else { continue }
            var matched = true
            switch key {
            case "producer", "farm", "washing station", "station", "cooperative", "co-op", "grower":
                if label.producer.isEmpty { label.producer = value }
            case "altitude", "elevation", "masl", "grown at":
                if label.altitude.isEmpty { label.altitude = value }
            case "variety", "varieties", "varietal", "varietals", "cultivar":
                if label.variety.isEmpty { label.variety = value }
            case "process", "processing", "method":
                label.process = label.process ?? LabelScanner.processMethod(from: value)
            case "roast", "roast level", "roast profile":
                label.roastLevel = label.roastLevel ?? LabelScanner.roastLevel(from: value)
            case "region", "area":
                if label.region.isEmpty { label.region = value }
            case "origin", "country":
                if label.origin.isEmpty { label.origin = value }
            case "notes", "tasting notes", "cup", "cup notes", "flavour", "flavor", "flavours", "flavors", "we taste":
                if label.tastingNotes.isEmpty { label.tastingNotes = noteTokens(value) }
            case "roasted", "roasted on", "roast date", "roast day":
                label.roastDate = label.roastDate ?? firstDate(in: value)
            default:
                matched = false
            }
            if matched { used.insert(index) }
        }

        // 2. Origin country (and region on the same line, e.g. "KENYA · NYERI").
        if label.origin.isEmpty {
            for (index, line) in lines.enumerated() where !used.contains(index) {
                guard let country = countries.first(where: { containsWord(line.text, $0) }) else { continue }
                label.origin = country
                let parts = split(line.text).filter { $0.caseInsensitiveCompare(country) != .orderedSame }
                if label.region.isEmpty, let region = parts.first, parts.count == 1 {
                    label.region = tidy(region)
                }
                used.insert(index)
                break
            }
        }

        // 3. Tasting notes: a line of separated words where at least one is on the flavor wheel.
        if label.tastingNotes.isEmpty {
            for (index, line) in lines.enumerated() where !used.contains(index) {
                let tokens = noteTokens(line.text)
                guard tokens.count >= 2, tokens.contains(where: { isWheelNote($0) }) else { continue }
                label.tastingNotes = tokens
                used.insert(index)
                break
            }
        }

        // 4. Roast date anywhere, and process / roast level mentioned without a key.
        if label.roastDate == nil {
            label.roastDate = firstDate(in: lines.map(\.text).joined(separator: "\n"))
        }
        let allText = lines.map(\.text).joined(separator: " ")
        if label.process == nil, let process = LabelScanner.processMethod(from: allText), process != .other {
            label.process = process
        }

        // 5. Roaster: a line that names a roastery.
        if let index = lines.indices.first(where: { !used.contains($0) && isRoasterLine(lines[$0].text) }) {
            label.roaster = tidy(lines[index].text)
            used.insert(index)
        }

        // 6. Name: the biggest remaining text that isn't boilerplate.
        let candidates = lines.indices.filter { index in
            !used.contains(index) && isNameCandidate(lines[index].text)
        }
        if let index = candidates.max(by: { lines[$0].height < lines[$1].height }) {
            label.name = tidy(lines[index].text)
        }

        return label
    }

    // MARK: - Helpers

    private static let keyPattern = try! NSRegularExpression(
        pattern: #"^\s*([A-Za-z][A-Za-z \-]{1,20}?)\s*[:\-–—]\s*(.+)$"#
    )

    private static func keyValue(_ text: String) -> (String, String)? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = keyPattern.firstMatch(in: text, range: range),
              let keyRange = Range(match.range(at: 1), in: text),
              let valueRange = Range(match.range(at: 2), in: text) else { return nil }
        let key = text[keyRange].lowercased().trimmingCharacters(in: .whitespaces)
        let value = tidy(String(text[valueRange]))
        return value.isEmpty ? nil : (key, value)
    }

    private static func split(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "·•,/|;+&"))
            .flatMap { $0.components(separatedBy: " and ") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func noteTokens(_ text: String) -> [String] {
        split(text)
            .filter { $0.split(separator: " ").count <= 3 && $0.count <= 30 }
            .map { FlavorWheel.canonical(tidy($0)) }
    }

    private static func isWheelNote(_ note: String) -> Bool {
        FlavorWheel.category(for: note) != nil
    }

    private static func containsWord(_ text: String, _ word: String) -> Bool {
        text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b",
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isRoasterLine(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["roaster", "roastery", "roasting co", "coffee co", "coffee company"].contains { lower.contains($0) }
    }

    private static func isNameCandidate(_ text: String) -> Bool {
        let lower = text.lowercased()
        let boilerplate = ["whole bean", "ground", "net wt", "250g", "340g", "1kg", "masl", "altitude", "www.", ".com", "@"]
        guard !boilerplate.contains(where: lower.contains) else { return false }
        guard text.rangeOfCharacter(from: .letters) != nil, text.count <= 40 else { return false }
        return keyValue(text) == nil
    }

    private static func firstDate(in text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range)
            .compactMap(\.date)
            .first { $0 <= .now && $0 > .now.addingTimeInterval(-86_400 * 365) }
    }

    /// Trims and turns SHOUTY LABEL TEXT into Title Case.
    private static func tidy(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let letters = trimmed.filter(\.isLetter)
        if !letters.isEmpty, letters == letters.uppercased(), letters.count > 3 {
            // Keep grade codes like "AA" or "SL28" uppercase.
            return trimmed.split(separator: " ").map { word in
                word.count <= 2 || word.contains(where: \.isNumber) ? String(word) : word.capitalized
            }.joined(separator: " ")
        }
        return trimmed
    }

    private static let countries = [
        "Ethiopia", "Kenya", "Rwanda", "Burundi", "Uganda", "Tanzania", "Democratic Republic of Congo", "DRC",
        "Congo", "Malawi", "Zambia", "Yemen", "Colombia", "Brazil", "Peru", "Bolivia", "Ecuador", "Guatemala",
        "Honduras", "El Salvador", "Nicaragua", "Costa Rica", "Panama", "Mexico", "Jamaica", "Haiti",
        "Dominican Republic", "Cuba", "Puerto Rico", "Hawaii", "Indonesia", "Sumatra", "Java", "Sulawesi",
        "Papua New Guinea", "Timor-Leste", "East Timor", "India", "Myanmar", "Thailand", "Vietnam", "Laos",
        "China", "Yunnan", "Taiwan", "Philippines", "Nepal",
    ]
}
