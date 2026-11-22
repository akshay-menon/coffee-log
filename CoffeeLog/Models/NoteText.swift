import Foundation
import SwiftData

/// Keeps note lists clean: one flavor per note, no duplicates.
nonisolated enum NoteText {
    private static let separators = CharacterSet(charactersIn: ",·•/|;+&\n")

    /// "Strawberry, Pecan & Toffee" → ["Strawberry", "Pecan", "Toffee"].
    static func split(_ raw: String) -> [String] {
        raw.components(separatedBy: separators)
            .flatMap { $0.components(separatedBy: " and ") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { !$0.isEmpty }
            .map { FlavorWheel.canonical($0) }
    }

    /// Splits combined entries and drops case-insensitive duplicates, keeping order.
    static func normalize(_ notes: [String]) -> [String] {
        var result: [String] = []
        for note in notes.flatMap(split) where !result.contains(where: { $0.caseInsensitiveCompare(note) == .orderedSame }) {
            result.append(note)
        }
        return result
    }

    /// One-off cleanup for notes saved before splitting existed. Safe to run on every launch.
    static func cleanUpSavedNotes(in context: ModelContext) {
        let coffees = (try? context.fetch(FetchDescriptor<Coffee>())) ?? []
        for coffee in coffees {
            let cleaned = normalize(coffee.roasterNotes)
            if cleaned != coffee.roasterNotes { coffee.roasterNotes = cleaned }
        }
        let tastings = (try? context.fetch(FetchDescriptor<Tasting>())) ?? []
        for tasting in tastings {
            let cleaned = normalize(tasting.flavorNotes)
            if cleaned != tasting.flavorNotes { tasting.flavorNotes = cleaned }
        }
    }
}
