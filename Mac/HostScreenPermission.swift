/// A successful ScreenCaptureKit request is stronger evidence than a negative
/// CoreGraphics preflight in the same process. Keep that evidence until capture
/// is denied or a previously positive preflight changes to negative.
struct HostScreenPermission {
    private(set) var allowed: Bool
    private var lastPreflight: Bool

    init(preflight: Bool) {
        allowed = preflight
        lastPreflight = preflight
    }

    mutating func refresh(preflight: Bool) {
        if preflight != lastPreflight { allowed = preflight }
        lastPreflight = preflight
    }

    mutating func verified() { allowed = true }
    mutating func denied() { allowed = false }
}
