import SwiftUI
import UIKit

/// A form row that shows the chosen notes and opens the flavor-wheel picker.
struct NotesField: View {
    let title: String
    @Binding var notes: [String]
    @State private var showingPicker = false

    var body: some View {
        Button {
            showingPicker = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .foregroundStyle(Color.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(Color(.tertiaryLabel))
                }
                if notes.isEmpty {
                    Text("Tap to choose notes")
                        .font(.subheadline)
                        .foregroundStyle(Color(.secondaryLabel))
                } else {
                    NoteChips(notes: notes)
                }
            }
        }
        .sheet(isPresented: $showingPicker) {
            NotePickerView(title: title, selection: $notes)
        }
    }
}

/// Two-step flavor-wheel picker with search: pick a family to expand its notes,
/// or search across all notes and add custom ones directly.
struct NotePickerView: View {
    let title: String
    @Binding var selection: [String]
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var expandedFamilies: Set<String> = []
    @State private var customNote = ""

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedCustom: String {
        customNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchMatches: [String] {
        guard !trimmedSearch.isEmpty else { return [] }
        let query = trimmedSearch.lowercased()
        var results: [String] = []
        for category in FlavorWheel.categories {
            let familyMatches = category.name.lowercased().contains(query)
                || category.keywords.contains { $0.lowercased().contains(query) }
            for note in category.notes {
                if familyMatches || note.lowercased().contains(query) {
                    results.append(note)
                }
            }
        }
        return results
    }

    var body: some View {
        NavigationStack {
            List {
                if !selection.isEmpty {
                    Section {
                        chipGrid(selection)
                    } header: {
                        HStack {
                            Text("Selected (\(selection.count))")
                            Spacer()
                            Button("Clear") {
                                withAnimation(.snappy) { selection.removeAll() }
                            }
                            .font(.caption.weight(.medium))
                            .textCase(nil)
                        }
                    }
                }

                if trimmedSearch.isEmpty {
                    Section("Flavor families") {
                        ForEach(FlavorWheel.categories) { category in
                            familyRow(category)
                        }
                    }

                    Section("Add your own") {
                        HStack {
                            TextField("e.g. Lemon curd", text: $customNote)
                                .onSubmit(addCustom)
                            Button("Add", action: addCustom)
                                .disabled(trimmedCustom.isEmpty)
                        }
                    }
                } else {
                    Section("Matching notes") {
                        if !searchMatches.isEmpty {
                            chipGrid(searchMatches)
                        }
                        if !isSelected(trimmedSearch) {
                            Button {
                                addNotes(from: trimmedSearch)
                                searchText = ""
                            } label: {
                                Label("Add “\(trimmedSearch)”", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.medium))
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or add a flavor")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: selection.count)
        }
    }

    private func familyRow(_ category: FlavorCategory) -> some View {
        let isExpanded = expandedFamilies.contains(category.id)
        let selectedInFamily = category.notes.filter { isSelected($0) }.count

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.snappy) {
                    if isExpanded {
                        expandedFamilies.remove(category.id)
                    } else {
                        expandedFamilies.insert(category.id)
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(category.color)
                        .frame(width: 12, height: 12)
                    Text(category.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    if selectedInFamily > 0 {
                        Text("\(selectedInFamily)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(category.color.opacity(0.2), in: Capsule())
                            .foregroundStyle(.primary)
                    }
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                chipGrid(category.notes)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 2)
    }

    private func chipGrid(_ notes: [String]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(notes, id: \.self) { note in
                Button {
                    withAnimation(.snappy) { toggle(note) }
                } label: {
                    NoteChip(note: note, isSelected: isSelected(note))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func isSelected(_ note: String) -> Bool {
        selection.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
    }

    private func toggle(_ note: String) {
        if let index = selection.firstIndex(where: { $0.caseInsensitiveCompare(note) == .orderedSame }) {
            selection.remove(at: index)
        } else {
            selection.append(note)
        }
    }

    private func addCustom() {
        addNotes(from: trimmedCustom)
        customNote = ""
    }

    private func addNotes(from text: String) {
        for note in NoteText.split(text) where !isSelected(note) {
            selection.append(note)
        }
    }
}

#Preview {
    @Previewable @State var notes = ["Blueberry", "Jasmine"]
    NotePickerView(title: "Flavor notes", selection: $notes)
}
