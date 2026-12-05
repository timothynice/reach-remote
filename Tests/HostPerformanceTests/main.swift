import AppKit
import Darwin

/// Runs the real host UI with hosting disabled only in this process's volatile defaults.
/// No login registration, screen capture, remote input, or saved-settings writes.
@MainActor
final class PerformanceDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await run() }
    }
    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
    private func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? info.phys_footprint : 0
    }
    private func measure(_ phase: String, seconds: Double = 4) async -> [String: Any] {
        let started = ProcessInfo.processInfo.systemUptime, cpu = cpuSeconds()
        try? await Task.sleep(for: .seconds(seconds))
        let duration = ProcessInfo.processInfo.systemUptime - started
        return ["phase": phase, "seconds": duration,
                "cpuPercentOfOneCore": (cpuSeconds() - cpu) / duration * 100,
                "physicalFootprintMiB": Double(footprint()) / 1_048_576]
    }
    private func closeTestWindows() {
        for window in NSApp.windows where window.title == "Reach" || window.title == "Reach Settings" {
            window.close()
        }
    }
    private func run() async {
        _ = HostModel.shared
        var phases = [[String: Any]]()
        phases.append(await measure("cold-idle"))
        HostSettingsWindow.shared.show(.general)
        try? await Task.sleep(for: .seconds(1))
        phases.append(await measure("settings-visible"))
        closeTestWindows()
        for _ in 0..<5 {
            HostSettingsWindow.shared.show(.general)
            HostPanelWindow.shared.show()
            try? await Task.sleep(for: .milliseconds(250))
            closeTestWindows()
            try? await Task.sleep(for: .milliseconds(250))
        }
        try? await Task.sleep(for: .seconds(1))
        phases.append(await measure("idle-after-closing-windows"))
        let report: [String: Any] = ["scope": "isolated host UI; connections disabled; no capture or relay",
                                     "os": ProcessInfo.processInfo.operatingSystemVersionString,
                                     "phases": phases]
        if let json = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            print(String(decoding: json, as: UTF8.self))
        }
        closeTestWindows()
        NSApp.terminate(nil)
    }
}

@main
struct HostPerformanceTest {
    @MainActor static func main() {
        UserDefaults.standard.setVolatileDomain(["allowConnections": false, "hostWelcomed": true], forName: UserDefaults.argumentDomain)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = PerformanceDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
