import Foundation

/// UI-independent, throwing RPC API for the negotiated Stud0Gen service v1.
/// Forward authenticated/disconnected/response events from the owning ReachPeer.
/// It does not install peer callbacks or retry mutating requests automatically.
@MainActor public final class ReachServiceConnection {
    public enum Failure: LocalizedError {
        case unavailable, disconnected, timeout, invalidRequest, busy, remote(String)
        public var errorDescription: String? {
            switch self {
            case .unavailable: return "Connect to a Mac running the updated Reach host."
            case .disconnected: return "Disconnected. Reconnect to resume the same job."
            case .timeout: return "Request timed out. Your Mac may still be working; resume the same job."
            case .invalidRequest: return "Unsupported or oversized service request."
            case .busy: return "Too many outstanding service requests."
            case .remote(let message): return message
            }
        }
    }
    private let peer: ReachPeer
    private var revision = UUID()
    private var pending: [UUID: CheckedContinuation<Data, Error>] = [:]
    private var timeouts: [UUID: Task<Void, Never>] = [:]
    public init(peer: ReachPeer) { self.peer = peer }
    public var available: Bool { peer.connected && peer.supportsServices }
    /// Authenticated signing-key fingerprint; never use a display name for ownership.
    public var hostID: String? { peer.connected ? peer.remoteIdentity.map(SavedMac.fingerprint) : nil }
    public func authenticated() { disconnected() }
    public func disconnected() {
        revision = UUID()
        for task in timeouts.values { task.cancel() }
        timeouts.removeAll()
        let calls = pending; pending.removeAll()
        for continuation in calls.values { continuation.resume(throwing: Failure.disconnected) }
    }
    public func receive(_ response: ReachServiceResponse) {
        timeouts.removeValue(forKey: response.id)?.cancel()
        guard let continuation = pending.removeValue(forKey: response.id) else { return }
        if let error = response.error { continuation.resume(throwing: Failure.remote(error)) }
        else { continuation.resume(returning: response.body) }
    }
    private func cancel(_ id: UUID) {
        timeouts.removeValue(forKey: id)?.cancel()
        pending.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }
    /// The RPC correlation ID is fresh; durable job IDs must remain unchanged on retry.
    /// Task cancellation stops this wait, not a job already accepted by the Mac.
    public func request<Body: Encodable, Response: Decodable>(
        _ operation: String, _ body: Body, as: Response.Type
    ) async throws -> Response {
        try Task.checkCancellation()
        guard available else { throw Failure.unavailable }
        guard pending.count < 64 else { throw Failure.busy }
        let envelope = ReachServiceRequest(operation: operation, body: try JSONEncoder().encode(body))
        guard envelope.isValid else { throw Failure.invalidRequest }
        let session = revision
        let bytes: Data = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(throwing: CancellationError()); return }
                pending[envelope.id] = continuation
                timeouts[envelope.id] = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(25)) } catch { return }
                    self?.timeouts.removeValue(forKey: envelope.id)
                    self?.pending.removeValue(forKey: envelope.id)?.resume(throwing: Failure.timeout)
                }
                peer.send(.serviceRequest(envelope))
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel(envelope.id) }
        }
        try Task.checkCancellation()
        guard session == revision else { throw Failure.disconnected }
        return try JSONDecoder().decode(Response.self, from: bytes)
    }
    /// Returns current grants. Missing grants trigger a Mac-side consent request;
    /// the caller must wait for the person to approve and query again.
    public func access() async throws -> ReachServiceAccess {
        try await request("access", ReachServiceAccess(scopes: []), as: ReachServiceAccess.self)
    }
}
