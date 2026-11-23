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
    @State private var altitude: String
    @State private var process: ProcessMethod
    @State private var roastLevel: RoastLevel
    @State private var hasRoastDate: Bool
    @State private var roastDate: Date
    @State private var roasterNotes: [String]
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var isScanning = false
    @State private var scanMessage: String?

    init(coffee: Coffee?) {
        self.coffee = coffee
        _name = State(initialValue: coffee?.name ?? "")
        _roaster = State(initialValue: coffee?.roaster ?? "")
        _origin = State(initialValue: coffee?.origin ?? "")
        _region = State(initialValue: coffee?.region ?? "")
        _producer = State(initialValue: coffee?.producer ?? "")
        _variety = State(initialValue: coffee?.variety ?? "")
        _altitude = State(initialValue: coffee?.altitude ?? "")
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
                            .overlay {
                                if isScanning {
                                    ProgressView()
                                        .frame(width: 72, height: 72)
                                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        VStack(alignment: .leading, spacing: 10) {
                            if CameraPicker.isAvailable {
                                Button("Take photo of bag", systemImage: "camera") { showingCamera = true }
                            }
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                Label(photoData == nil ? "Choose photo" : "Choose another", systemImage: "photo.on.rectangle")
                            }
                            if photoData != nil && !isScanning {
                                Button("Remove photo", systemImage: "trash", role: .destructive) {
                                    photoData = nil
                                    photoItem = nil
                                    scanMessage = nil
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                        .disabled(isScanning)
                    }
                } footer: {
                    if isScanning {
                        Text("Reading the label…")
                    } else if let scanMessage {
                        Text(scanMessage)
                    } else if photoData == nil {
                        Text("Photograph the bag and the details below are filled in from its label.")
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
                    TextField("Altitude, e.g. 1,800 masl", text: $altitude)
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
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        useImage(image)
                    }
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraPicker { image in useImage(image) }
                    .ignoresSafeArea()
            }
        }
    }

    /// Stores a small copy of the photo, then reads the label to fill in the form.
    private func useImage(_ image: UIImage) {
        photoData = image.resized(maxSide: 1200).jpegData(compressionQuality: 0.8)
        let scanImage = image.resized(maxSide: 2400)
        scanMessage = nil
        isScanning = true
        Task {
            defer { isScanning = false }
            do {
                let result = try await LabelScanner.scan(scanImage)
                var message = apply(result.label)
                if !result.usedAppleIntelligence {
                    message += " Used basic label reading without Apple Intelligence."
                    if let reason = result.fallbackReason { message += " \(reason)" }
                }
                withAnimation { scanMessage = message }
            } catch {
                scanMessage = error.localizedDescription
            }
        }
    }

    /// Fills empty fields from the scanned label. Never overwrites text you've already typed.
    private func apply(_ label: ScannedLabel) -> String {
        var filled = 0
        func fill(_ field: inout String, with value: String) {
            guard field.trimmingCharacters(in: .whitespaces).isEmpty, !value.isEmpty else { return }
            field = value
            filled += 1
        }
        fill(&name, with: label.name)
        fill(&roaster, with: label.roaster)
        fill(&origin, with: label.origin)
        fill(&region, with: label.region)
        fill(&producer, with: label.producer)
        fill(&variety, with: label.variety)
        fill(&altitude, with: label.altitude)
        if let value = label.process {
            process = value
            filled += 1
        }
        if let value = label.roastLevel {
            roastLevel = value
            filled += 1
        }
        if let value = label.roastDate {
            roastDate = value
            hasRoastDate = true
            filled += 1
        }
        let newNotes = label.tastingNotes.filter { note in
            !roasterNotes.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
        }
        if !newNotes.isEmpty {
            roasterNotes.append(contentsOf: newNotes)
            filled += 1
        }
        return filled == 0
            ? "Couldn't find coffee details on that label. Fill them in below."
            : "Filled in \(filled) \(filled == 1 ? "detail" : "details") from the label. Check them before saving."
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
        target.altitude = altitude.trimmingCharacters(in: .whitespaces)
        target.process = process
        target.roastLevel = roastLevel
        target.roastDate = hasRoastDate ? roastDate : nil
        target.roasterNotes = NoteText.normalize(roasterNotes)
        target.photoData = photoData
        dismiss()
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
