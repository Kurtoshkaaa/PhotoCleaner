import UIKit

@MainActor
enum MediaBudget {

    /*
     MARK: - Properties
     */

    static let key = "pauseEnergyIntensiveScans"
    static var shouldPauseScans: Bool {
        let automatic = UserDefaults.standard.object(forKey: key) as? Bool ?? true
        return isHot || (automatic && (ProcessInfo.processInfo.isLowPowerModeEnabled || isBatteryLow))
    }

    static var preloadCount: Int {
        if isHot || isMemoryLimited { return 0 }
        if ProcessInfo.processInfo.isLowPowerModeEnabled || isBatteryLow { return 1 }
        return ProcessInfo.processInfo.physicalMemory >= 6_000_000_000 ? 3 : 2
    }

    static var thumbnailScale: CGFloat {
        if isMemoryLimited || isHot { return 0.5 }
        return preloadCount <= 1 ? 0.75 : 1
    }

    private static var isMemoryLimited: Bool {
        Date.now < memoryDeadline || ProcessInfo.processInfo.physicalMemory < 3_000_000_000
    }

    private static var memoryDeadline = Date.distantPast

    private static var isBatteryLow: Bool {
        let device = UIDevice.current
        return device.batteryState == .unplugged && device.batteryLevel >= 0 && device.batteryLevel < 0.15
    }

    private static var isHot: Bool {
        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical: true
        default: false
        }
    }

    /*
     MARK: - Actions
     */

    static func reduceMemory() {
        memoryDeadline = Date.now.addingTimeInterval(90)
    }
}
