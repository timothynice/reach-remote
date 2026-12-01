import Combine
import Foundation
import ServiceManagement

/// Uses the system's state as the source of truth, including changes made in System Settings.
@MainActor
final class HostLoginItem: ObservableObject {
    static let shared = HostLoginItem()
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?
    private let defaults: UserDefaults
    private let defaultAppliedKey = "reach.loginItem.defaultApplied"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var enabled: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func enableOnFirstLaunch() {
        // Apply the default once. Never undo a later opt-out in Reach or System Settings.
        guard !defaults.bool(forKey: defaultAppliedKey) else { refresh(); return }
        defaults.set(true, forKey: defaultAppliedKey)
        refresh()
        if !enabled { setEnabled(true) }
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(true, forKey: defaultAppliedKey)
        errorMessage = nil
        refresh()
        do {
            if enabled && !self.enabled {
                try SMAppService.mainApp.register()
            } else if !enabled && self.enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "Couldn’t change Start at login. \(error.localizedDescription)"
        }
        refresh()
    }

    func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
