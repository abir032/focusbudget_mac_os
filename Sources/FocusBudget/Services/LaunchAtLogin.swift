import ServiceManagement

enum LaunchAtLogin {
    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {}
    }
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
}
