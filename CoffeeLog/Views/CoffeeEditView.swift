import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Add a new coffee (coffee == nil) or edit an existing one.
struct CoffeeEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let coffee: Coffee?

    @State private var name: String
    @State private var roaster: String
    @State private var origin: String
    @State private var region: String
    @State private var producer: String
    @State private var variety: String
    @State private var process: ProcessMethod
    @State private var roastLevel: RoastLevel
    @State private var hasRoastDate: Bool
    @State private var roastDate: Date
    @State private var roasterNotes: [String]
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?

    init(coffee: Coffee?) {
        self.coffee = coffee
        _name = State(initialValue: coffee?.name ?? "")
        _roaster = State(initialValue: coffee?.roaster ?? "")
        _origin = State(initialValue: coffee?.origin ?? "")
        _region = State(initialValue: coffee?.region ?? "")
        _producer = State(initialValue: coffee?.producer ?? "")
        _variety = State(initialValue: coffee?.variety ?? "")
        _process = State(initialValue: coffee?.process ?? .washed)
        _roastLevel = State(initialValue: coffee?.roastLevel ?? .light)
        _hasRoastDate = State(initialValue: coffee?.roastDate != nil)
        _roastDate = State(initialValue: coffee?.roastDate ?? .now)
        _roasterNotes = State(initialValue: coffee?.roasterNotes ?? [])
        _photoData = State(initialValue: coffee?.photoData)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        CoffeeThumbnail(data: photoData, size: 72)
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Text(photoData == nil ? "Add photo of the bag" : "Change photo")
                        }
                        if photoData != nil {
                            Spacer()
                            Button("Remove", role: .destructive) {
                                photoData = nil
                                photoItem = nil
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                Section("Coffee") {
                    TextField("Name", text: $name)
                    TextField("Roaster", text: $roaster)
                }

                Section("Origin") {
                    TextField("Country", text: $origin)
                    TextField("Region", text: $region)
                    TextField("Producer / farm", text: $producer)
                    TextField("Variety", text: $variety)
                }

                Section("Roast") {
                    Picker("Process", selection: $process) {
                        ForEach(ProcessMethod.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Roast level", selection: $roastLevel) {
                        ForEach(RoastLevel.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Roast date", isOn: $hasRoastDate.animation())
                    if hasRoastDate {
                        DatePicker("Roasted on", selection: $roastDate, in: ...Date.now, displayedComponents: .date)
                    }
                }

                Section {
                    NotesField(title: "Roaster's notes", notes: $roasterNotes)
                } footer: {
                    Text("The tasting notes printed on the bag.")
                }
            }
            .navigationTitle(coffee == nil ? "New coffee" : "Edit coffee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!canSave)
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        photoData = Self.downscaled(data)
                    }
                }
            }
        }
    }

    private func save() {
        let target = coffee ?? Coffee()
        if coffee == nil { context.insert(target) }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.roaster = roaster.trimmingCharacters(in: .whitespaces)
        target.origin = origin.trimmingCharacters(in: .whitespaces)
        target.region = region.trimmingCharacters(in: .whitespaces)
        target.producer = producer.trimmingCharacters(in: .whitespaces)
        target.variety = variety.trimmingCharacters(in: .whitespaces)
        target.process = process
        target.roastLevel = roastLevel
        target.roastDate = hasRoastDate ? roastDate : nil
        target.roasterNotes = roasterNotes
        target.photoData = photoData
        dismiss()
    }

    /// Keep stored photos small: longest side 1200 px, JPEG.
    private static func downscaled(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 1200
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

#Preview("New") {
    CoffeeEditView(coffee: nil)
        .modelContainer(SampleData.container)
}

#Preview("Edit") {
    CoffeeEditView(coffee: SampleData.coffee)
        .modelContainer(SampleData.container)
}
