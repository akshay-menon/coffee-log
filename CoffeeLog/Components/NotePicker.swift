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
                        .foregroundStyle(Color.secondaryInk)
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

/// Two-step flavor-wheel picker with search: pick a family to browse its notes,
/// or search across all notes and add custom ones directly.
struct NotePickerView: View {
    let title: String
    @Binding var selection: [String]
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 42
    @State private var family: String?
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
            PrintList {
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
                    Section(header: PrintHeading("Flavor families")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                                 count: type >= .xxLarge ? 1 : 2), spacing: 8) {
                            ForEach(FlavorWheel.categories) { category in
                                familyTile(category)
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowSeparator(.hidden)
                    }

                    Section(header: PrintHeading("Add your own")) {
                        HStack {
                            TextField("e.g. Lemon curd", text: $customNote)
                                .onSubmit(addCustom)
                            Button("Add", action: addCustom)
                                .disabled(trimmedCustom.isEmpty)
                        }
                    }
                } else {
                    Section(header: PrintHeading("Matching notes")) {
                        let matches = searchMatches
                        if !matches.isEmpty {
                            chipGrid(matches)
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
            .navigationDestination(item: $family) { name in
                if let category = FlavorWheel.categories.first(where: { $0.name == name }) {
                    familyNotes(category)
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: selection.count)
    }

    private func familyTile(_ category: FlavorCategory) -> some View {
        let print = BagPrint.family(category.name)
        let count = category.notes.filter { isSelected($0) }.count
        return Button {
            family = category.name
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PrintTile(style: print, size: 36)
                    Spacer(minLength: 4)
                    if count > 0 {
                        Text("\(Image(systemName: "checkmark")) \(count)")
                            .font(.caption.bold())
                    }
                    Image(systemName: "arrow.up.right").font(.subheadline.bold())
                }
                Text(category.name)
                    .font(.headline).tracking(-0.4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: titleHeight, alignment: .topLeading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.black)
            .background(print.color)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.name)
        .accessibilityValue(count == 0 ? "" : "\(count) selected")
    }

    private func familyNotes(_ category: FlavorCategory) -> some View {
        let print = BagPrint.family(category.name)
        return PrintList {
            HStack(spacing: 14) {
                PrintTile(style: print, size: 60)
                Text(category.name).font(.title2.bold()).tracking(-0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .foregroundStyle(.black)
            .background(print.color)
            .listRowSeparator(.hidden)
            chipGrid(category.notes)
            let otherNotes = selection.filter { selected in
                !category.notes.contains { $0.caseInsensitiveCompare(selected) == .orderedSame }
            }
            if !otherNotes.isEmpty {
                Section(header: PrintHeading("Other selected notes")) {
                    chipGrid(otherNotes)
                }
            }
        }
        .navigationTitle("Flavor notes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func chipGrid(_ notes: [String]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(notes, id: \.self) { note in
                let selected = isSelected(note)
                Button {
                    withAnimation(.snappy) { toggle(note) }
                } label: {
                    NoteChip(note: note, isSelected: selected)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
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
