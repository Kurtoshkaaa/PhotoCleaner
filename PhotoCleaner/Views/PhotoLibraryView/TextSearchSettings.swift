import SwiftUI

struct TextSearchSettings: View {

    /*
     MARK: - Properties
     */

    @AppStorage(PhotoTextIndex.enabledKey) private var isEnabled = false
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.scenePhase) private var phase
    @State private var isBuilding = false
    @State private var processed = 0
    @State private var indexed = 0
    @State private var total = 0

    /*
     MARK: - Body
     */

    var body: some View {
        Form {
            Section {
                Toggle("Search inside photos", isOn: $isEnabled)
            } footer: {
                Text("Read text on this device, including private messages and codes in screenshots. The index stays in memory until the app closes or you clear it. Cloud originals are skipped.")
            }
            if isEnabled {
                Section {
                    if isBuilding {
                        ProgressView(value: Double(processed), total: Double(max(1, total)))
                        Text("\(processed) of \(total) analyzed")
                        if library.isAnalysisConstrained {
                            Text("Waiting for more power or a cooler device. Scanning will resume automatically.")
                                .font(.footnote)
                        }
                        Button("Pause") { isBuilding = false }
                    } else {
                        Button("Index local photos", systemImage: "text.viewfinder") {
                            processed = 0
                            indexed = 0
                            isBuilding = true
                        }
                        .disabled(library.photos.isEmpty)
                    }

                    if indexed > 0 || processed > 0 {
                        Text("Photos with text · \(indexed)")
                    }
                    Button("Clear text index", role: .destructive) {
                        clearIndex()
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .background { PhotoCleanerBackground() }
        .navigationTitle("Search inside photos")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if isEnabled { indexed = await PhotoTextIndex.shared.countIndexed }
        }
        .onChange(of: isEnabled) {
            if !isEnabled { clearIndex() }
        }
        .onChange(of: phase) {
            if phase != .active { isBuilding = false }
        }
        .task(id: isBuilding) {
            guard
                isBuilding
            else { return }

            let items = library.photos.filter { !$0.isVideo }
            total = items.count
            await library.waitForAnalysisBudget()
            if Task.isCancelled { return }
            await PhotoTextIndex.shared.build(items) { position, count in
                processed = position
                indexed = count
                if position < total { await library.waitForAnalysisBudget() }
            }
            if !Task.isCancelled { isBuilding = false }
        }
    }

    /*
     MARK: - Actions
     */

    private func clearIndex() {
        isBuilding = false
        processed = 0
        indexed = 0
        Task { await PhotoTextIndex.shared.clear() }
    }
}
