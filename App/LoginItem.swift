import Observation
import ServiceManagement

/// "Open at login". macOS keeps the truth, so this only asks and tells.
@Observable
final class LoginItem {
    private(set) var isOn = SMAppService.mainApp.status == .enabled

    func refresh() { isOn = SMAppService.mainApp.status == .enabled }

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Bellboy couldn't change the login item: \(error.localizedDescription)")
        }
        refresh()
        // macOS sometimes wants you to confirm it in System Settings.
        if on, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
