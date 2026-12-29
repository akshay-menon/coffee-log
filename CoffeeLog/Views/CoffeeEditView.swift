import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Add a new coffee (coffee == nil) or edit an existing one.
struct CoffeeEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let coffee: Coffee?
    private let style: BagPrint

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
    @State private var cameraDenied = false
    @State private var showingDetails = false
    @State private var loadingPhoto = false
    @State private var photoFailed = false
    @Environment(\.openURL) private var openURL
    @State private var isScanning = false
    @State private var scanMessage: String?

    init(coffee: Coffee?, newNumber: Int = 1) {
        style = coffee?.printStyle ?? BagPrint(number: newNumber)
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
            if coffee == nil {
                newBag
                    .navigationDestination(isPresented: $showingDetails) { details }
            } else {
                details
            }
        }
        .printTheme(style)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            loadingPhoto = true
            Task {
                defer { loadingPhoto = false; photoItem = nil }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    photoFailed = true
                    return
                }
                useImage(image)
            }
        }
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { image in useImage(image) }
                .ignoresSafeArea()
        }
        .alert("Camera access is off", isPresented: $cameraDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access in Settings or choose a photo from your library.")
        }
        .alert("Couldn’t open this photo", isPresented: $photoFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try a different photo or enter the details manually.")
        }
    }

    private func takePhoto() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: cameraDenied = true
        default: showingCamera = true
        }
    }

    private var newBag: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Text("New bag").font(.title.bold()).tracking(-1)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.title3.weight(.medium))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Cancel")
                }
                .padding(.vertical, 12)

                Group {
                    if CameraPicker.isAvailable {
                        Button(action: takePhoto) {
                            LabelPoster(style: style, camera: true)
                        }
                        .accessibilityLabel("Take photo")
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            LabelPoster(style: style, camera: false)
                        }
                        .accessibilityLabel("Photo library")
                    }
                }
                .accessibilityHint("Fills in the coffee details from the bag label")
                .padding(.bottom, 8)
                if CameraPicker.isAvailable {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        entryRow("Photo library", icon: "photo")
                    }
                    Divider()
                }
                Button { showingDetails = true } label: {
                    entryRow(photoData == nil && name.isEmpty ? "Enter manually" : "Continue editing",
                             icon: "pencil")
                }
                if loadingPhoto || isScanning {
                    ProgressView(loadingPhoto ? "Opening photo…" : "Reading the label…")
                }
            }
            .disabled(loadingPhoto || isScanning)
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
        }
        .background(Color.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func entryRow(_ title: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 22)
            Text(title)
            Spacer()
            Image(systemName: "arrow.right").accessibilityHidden(true)
        }
        .font(.body.weight(.semibold))
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    private var details: some View {
        PrintList {
            Section {
                HStack(spacing: 16) {
                    Group {
                        if let photoData {
                            BagPhoto(data: photoData, maxPixels: 216, fill: true)
                                .frame(width: 72, height: 72).clipped()
                        } else {
                            PrintTile(style: style, size: 72)
                        }
                    }
                    .overlay {
                        if isScanning || loadingPhoto {
                            ProgressView()
                                .frame(width: 72, height: 72)
                                .background(.ultraThinMaterial, in: Rectangle())
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if CameraPicker.isAvailable {
                            Button(action: takePhoto) {
                                Label("Take photo of bag", systemImage: "camera")
                                    .frame(minHeight: 44)
                            }
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(photoData == nil ? "Choose photo" : "Choose another", systemImage: "photo.on.rectangle")
                                .frame(minHeight: 44)
                        }
                        if photoData != nil && !isScanning {
                            Button(role: .destructive) {
                                photoData = nil
                                photoItem = nil
                                scanMessage = nil
                            } label: {
                                Label("Remove photo", systemImage: "trash").frame(minHeight: 44)
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(isScanning || loadingPhoto)
                }
            } footer: {
                if loadingPhoto {
                    Text("Opening photo…")
                } else if isScanning {
                    Text("Reading the label…")
                } else if let scanMessage {
                    Text(scanMessage)
                } else if photoData == nil {
                    Text("Photograph the bag and the details below are filled in from its label.")
                }
            }

            Section(header: PrintHeading("Coffee")) {
                TextField("Name", text: $name)
                TextField("Roaster", text: $roaster)
            }

            Section(header: PrintHeading("Origin")) {
                TextField("Country", text: $origin)
                TextField("Region", text: $region)
                TextField("Producer / farm", text: $producer)
                TextField("Variety", text: $variety)
                TextField("Altitude, e.g. 1,800 masl", text: $altitude)
            }

            Section(header: PrintHeading("Roast")) {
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
        .navigationTitle(coffee == nil ? "New bag" : "Edit coffee")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if coffee != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!canSave || loadingPhoto || isScanning)
            }
        }
    }

    /// Stores a small copy of the photo, then reads the label to fill in the form.
    private func useImage(_ image: UIImage) {
        if coffee == nil { showingDetails = true }
        scanMessage = nil
        isScanning = true
        Task {
            defer { isScanning = false }
            let prepared = await BagPhoto.prepare(image)
            photoData = prepared.jpeg
            do {
                let result = try await LabelScanner.scan(prepared.scan)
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
        if coffee == nil {
            target.printNumber = style.number
            context.insert(target)
        }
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
        if coffee == nil { BrewResearch.warm(target) }
        dismiss()
    }
}

private struct LabelPoster: View {
    let style: BagPrint
    let camera: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Scan the label").printCaption()
                Spacer()
                Image(systemName: camera ? "camera" : "photo").font(.title3)
            }
            ZStack {
                GeometryReader { proxy in
                    Path { path in
                        for x: CGFloat in [0, proxy.size.width] {
                            for y: CGFloat in [0, proxy.size.height] {
                                path.move(to: CGPoint(x: x == 0 ? 30 : x - 30, y: y))
                                path.addLine(to: CGPoint(x: x, y: y))
                                path.addLine(to: CGPoint(x: x, y: y == 0 ? 30 : y - 30))
                            }
                        }
                    }
                    .stroke(.black, lineWidth: 3)
                }
                .frame(maxWidth: 240, maxHeight: 192)
                bag
                    .rotationEffect(.degrees(-7))
                    .shadow(color: .black.opacity(0.22), radius: 0, x: 6, y: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 248)
            HStack(spacing: 12) {
                Text(camera ? "Take photo" : "Photo library").font(.headline)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(width: 34, height: 34)
                    .background(style.color, in: Circle())
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 11)
            .foregroundStyle(.white)
            .background(.black, in: RoundedRectangle(cornerRadius: 13))
        }
        .padding(16)
        .foregroundStyle(.black)
        .background(style.color)
        .contentShape(Rectangle())
    }

    private var bag: some View {
        ZStack {
            let outline = Path { path in
                path.addLines([CGPoint(x: 5, y: 0), CGPoint(x: 121, y: 0),
                               CGPoint(x: 117, y: 50), CGPoint(x: 126, y: 180),
                               CGPoint(x: 113, y: 190), CGPoint(x: 13, y: 190),
                               CGPoint(x: 0, y: 180), CGPoint(x: 9, y: 50)])
                path.closeSubpath()
            }
            outline.fill(Color(red: 1, green: 0.99, blue: 0.96))
            outline.stroke(.black, lineWidth: 2)
            Path { path in
                for y: CGFloat in [9, 17, 180] {
                    let inset: CGFloat = y == 180 ? 0 : 6
                    path.move(to: CGPoint(x: inset, y: y))
                    path.addLine(to: CGPoint(x: 126 - inset, y: y))
                }
                for x: CGFloat in [9, 117] {
                    path.move(to: CGPoint(x: x, y: 50))
                    path.addLine(to: CGPoint(x: x < 63 ? 13 : 113, y: 180))
                }
            }
            .stroke(.black, lineWidth: 1.5)
            VStack(spacing: 6) {
                Text("Guji\nHambela")
                    .font(.system(size: 17, weight: .heavy))
                    .tracking(-0.7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PrintTile(style: style, size: 66)
            }
            .padding(7)
            .frame(width: 94)
            .background(style.color)
            .offset(y: 4)
        }
        .frame(width: 126, height: 190)
        .accessibilityHidden(true)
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
