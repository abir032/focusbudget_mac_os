import Foundation
import IOKit.ps

/// Nothing animates in Low Power Mode, or on battery below 20% (spec 8.5).
@MainActor
enum Power {
    static let changed = Notification.Name("FocusBudgetPowerChanged")
    private(set) static var batteryLow = false
    private static var watching = false

    static var saving: Bool {
        watch()
        return batteryLow || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private static func watch() {
        guard !watching else { return }
        watching = true
        batteryLow = read()
        // macOS calls this when the charge or the power source changes, so nothing has to ask.
        if let source = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { Power.update() } }, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in NotificationCenter.default.post(name: changed, object: nil) }
    }
    private static func update() {
        let low = read()
        guard low != batteryLow else { return }
        batteryLow = low
        NotificationCenter.default.post(name: changed, object: nil)
    }
    private static func read() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            return isLow(onBattery: d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, charge: d[kIOPSCurrentCapacityKey] as? Int ?? 100, of: d[kIOPSMaxCapacityKey] as? Int ?? 100)
        }
        return false
    }
    nonisolated static func isLow(onBattery: Bool, charge: Int, of full: Int) -> Bool { onBattery && full > 0 && charge * 100 < 20 * full }
}
