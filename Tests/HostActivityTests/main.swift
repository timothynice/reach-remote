import Foundation

@MainActor
final class WeakActivity {
    weak var value: HostActivity?
    init(_ value: HostActivity?) { self.value = value }
}

@main
struct HostActivityTests {
    @MainActor
    static func main() {
        var maintenance = 0
        var clipboard = 0
        var activity: HostActivity? = HostActivity(maintenanceInterval: 0.02, clipboardInterval: 0.02)
        activity?.onMaintenance = { maintenance += 1 }
        activity?.onClipboard = { clipboard += 1 }
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.12)) }
        func check(_ condition: Bool, _ message: String) {
            guard condition else { fatalError(message) }
        }
        func update(visible: Bool = false, connected: Bool = false, streaming: Bool = false,
                    clipboardEnabled: Bool = false, sleeping: Bool = false) {
            activity?.update(interfaceVisible: visible, connected: connected, streaming: streaming,
                             clipboardEnabled: clipboardEnabled, sleeping: sleeping)
        }
        update()
        wait()
        check(maintenance == 0 && clipboard == 0, "Idle host must schedule no polling")
        update(visible: true)
        wait()
        check(maintenance > 0 && clipboard == 0, "Visible UI must refresh permissions without clipboard work")
        let visibleCount = maintenance
        update()
        wait()
        check(maintenance == visibleCount, "Closing the last interface must stop permission polling")
        update(connected: true, clipboardEnabled: true)
        wait()
        check(clipboard > 0 && maintenance > visibleCount, "Authenticated sessions must refresh permissions and opted-in clipboard without video")
        let connectedCount = maintenance
        let clipboardCount = clipboard
        update(clipboardEnabled: true)
        wait()
        check(clipboard == clipboardCount && maintenance == connectedCount, "Disconnect must stop polling even with clipboard opt-in")
        update(connected: true, streaming: true)
        wait()
        check(maintenance > visibleCount && clipboard == clipboardCount, "Streaming needs maintenance, clipboard needs opt-in")
        let streamingCount = maintenance
        update(visible: true, connected: true, streaming: true, clipboardEnabled: true, sleeping: true)
        wait()
        check(maintenance == streamingCount && clipboard == clipboardCount, "Sleep must stop all polling")
        for _ in 0..<100 { update(visible: true, connected: true, streaming: true, clipboardEnabled: true) }
        wait()
        check((1...9).contains(maintenance - streamingCount) && (1...9).contains(clipboard - clipboardCount),
              "Wake and repeated updates must resume one timer of each kind")
        let finalMaintenance = maintenance, finalClipboard = clipboard
        let released = WeakActivity(activity)
        activity = nil
        wait()
        check(released.value == nil && maintenance == finalMaintenance && clipboard == finalClipboard,
              "Deallocation must invalidate timers without retaining their owner")
        print("PASS: idle/visible/streaming/clipboard/disconnect/sleep/wake timer lifecycle and deallocation")
    }
}
