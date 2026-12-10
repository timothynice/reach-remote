#if canImport(ReachKit)
import ReachKit
#endif
import Foundation

/// Owns only work needed by a visible interface or an authenticated session.
/// Discovery and relay sockets remain event driven and are managed by ReachPeer.
@MainActor
final class HostActivity {
    // Mutated only on MainActor. Foundation permits invalidation from deinit's thread.
    private final class Timers: @unchecked Sendable {
        var maintenance: Timer?
        var clipboard: Timer?
        deinit { maintenance?.invalidate(); clipboard?.invalidate() }
    }
    private let timers = Timers()
    private let maintenanceInterval: TimeInterval
    private let clipboardInterval: TimeInterval
    var onMaintenance: (() -> Void)?
    var onClipboard: (() -> Void)?

    init(maintenanceInterval: TimeInterval = 2, clipboardInterval: TimeInterval = 0.8) {
        self.maintenanceInterval = maintenanceInterval
        self.clipboardInterval = clipboardInterval
    }

    func update(interfaceVisible: Bool, connected: Bool, streaming: Bool,
                clipboardEnabled: Bool, sleeping: Bool) {
        setTimer(&timers.maintenance, needed: !sleeping && (interfaceVisible || connected || streaming),
                 interval: maintenanceInterval) { [weak self] in self?.onMaintenance?() }
        setTimer(&timers.clipboard, needed: !sleeping && connected && clipboardEnabled,
                 interval: clipboardInterval) { [weak self] in self?.onClipboard?() }
    }

    private func setTimer(_ timer: inout Timer?, needed: Bool, interval: TimeInterval,
                          action: @escaping @MainActor @Sendable () -> Void) {
        guard needed else { timer?.invalidate(); timer = nil; return }
        guard timer == nil else { return }
        let next = Timer(timeInterval: interval, repeats: true) { _ in
            // Foundation delivers these timers on the main run loop.
            MainActor.assumeIsolated { action() }
        }
        next.tolerance = interval * 0.2
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

}
