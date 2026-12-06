@main
struct HostPermissionTests {
    static func main() {
        var permission = HostScreenPermission(preflight: false)
        precondition(!permission.allowed, "A fresh denial must not be presented as authorized")
        permission.verified()
        for _ in 0..<10 { permission.refresh(preflight: false) }
        precondition(permission.allowed, "Stale preflight polling must not undo successful ScreenCaptureKit access")
        permission.denied()
        precondition(!permission.allowed, "Capture denial must clear earlier successful evidence")
        permission.refresh(preflight: false)
        precondition(!permission.allowed, "A denied request must stay denied during polling")
        permission.verified()
        precondition(permission.allowed, "A retry after granting access must recover without relaunching")
        permission.refresh(preflight: true)
        permission.refresh(preflight: false)
        precondition(!permission.allowed, "Revoking a previously positive preflight must invalidate access")
        permission.refresh(preflight: true)
        precondition(permission.allowed, "A new system grant must recover")
        permission.denied()
        permission.refresh(preflight: true)
        precondition(!permission.allowed, "An unchanged preflight must not override an actual capture denial")
        print("PASS: stale preflight, capture verification, denial, retry and revocation")
    }
}
