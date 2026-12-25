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

    /// New and edited notes are normalized on save. Only scan pre-existing rows once.
    static func cleanUpSavedNotes(in context: ModelContext) {
        let migration = "didNormalizeSavedNotesV1"
        guard !UserDefaults.standard.bool(forKey: migration),
              let coffees = try? context.fetch(FetchDescriptor<Coffee>()),
              let tastings = try? context.fetch(FetchDescriptor<Tasting>()) else { return }
        for coffee in coffees {
            let cleaned = normalize(coffee.roasterNotes)
            if cleaned != coffee.roasterNotes { coffee.roasterNotes = cleaned }
        }
        for tasting in tastings {
            let cleaned = normalize(tasting.flavorNotes)
            if cleaned != tasting.flavorNotes { tasting.flavorNotes = cleaned }
        }
        do {
            if context.hasChanges { try context.save() }
            UserDefaults.standard.set(true, forKey: migration)
        } catch {
            // Retry on the next launch if the store could not save the cleanup.
        }
    }
}
