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

/// Flavor-wheel grid grouped by category, plus custom notes.
struct NotePickerView: View {
    let title: String
    @Binding var selection: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var customNote = ""

    private var trimmedCustom: String {
        customNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            List {
                if !selection.isEmpty {
                    Section("Selected") {
                        chipGrid(selection)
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

                ForEach(FlavorWheel.categories) { category in
                    Section(category.name) {
                        chipGrid(category.notes)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func chipGrid(_ notes: [String]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(notes, id: \.self) { note in
                Button {
                    toggle(note)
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
        // "Strawberry, pecan" adds two notes.
        for note in NoteText.split(trimmedCustom) where !isSelected(note) {
            selection.append(note)
        }
        customNote = ""
    }
}

#Preview {
    @Previewable @State var notes = ["Blueberry", "Jasmine"]
    NotePickerView(title: "Flavor notes", selection: $notes)
}
