import SwiftUI

struct ResourcePreferences: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @AppStorage(MediaBudget.key) private var isAutomatic = true
    @State private var bytes: Int64?
    @State private var isClearing = false
    @State private var isConfirming = false

    /*
     MARK: - Body
     */

    var body: some View {
        SettingsGlassGroup(title: "Resources") {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Pause scans to save battery", isOn: $isAutomatic)
                Text("Pauses in Low Power Mode or below 15% when unplugged. Scans always pause if the device gets hot.")
                    .font(.footnote).foregroundStyle(.secondary)
                Divider()
                LabeledContent("Analysis cache", value: bytes?.fileSizeTitle ?? "…")
                Text("Clearing the cache keeps photos, completed results and decisions. The next scan may take longer.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Clear analysis cache", systemImage: "trash") { isConfirming = true }
                    .photoControlStyle()
                    .disabled(bytes == nil || bytes == 0 || isClearing || library.scanProgress != nil || library.isScanPaused)
                if library.scanProgress != nil || library.isScanPaused {
                    Text("Finish the scan before clearing the cache.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 16)
        }
        .onChange(of: isAutomatic) { library.updateEnergyPolicy() }
        .task(id: library.scanProgress != nil) { bytes = await MediaScanCache.shared.getSize() }
        .confirmationDialog("Clear analysis cache?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Clear analysis cache", role: .destructive, action: clearCache)
            Button("Cancel", role: .cancel) {}
        }
    }

    /*
     MARK: - Actions
     */

    private func clearCache() {
        guard
            library.scanProgress == nil,
            !library.isScanPaused
        else { return }

        isClearing = true
        Task {
            bytes = await MediaScanCache.shared.clearCompleted()
            isClearing = false
        }
    }
}
