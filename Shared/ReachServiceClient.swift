import Foundation
import Combine

@MainActor public final class ReachServiceClient: ObservableObject {
    @Published public private(set) var history: [ReachRemoteJobSummary] = []
    @Published public private(set) var references: [ReachReferenceInfo] = []
    @Published public private(set) var models: [ReachRemoteModel] = []
    @Published public private(set) var job: ReachRemoteJob?
    @Published public private(set) var request: ReachGenerationRequest?
    @Published public private(set) var result: URL?
    @Published public private(set) var message = "Connect to your Mac. It must be awake with Reach running."
    @Published public private(set) var working = false
    @Published public private(set) var authorized = false
    private let peer: ReachPeer
    private var host: String?
    public let connection: ReachServiceConnection
    public lazy var transfers = ReachServiceTransfers(connection: connection)
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let root: URL
    private var requested = false
    public init(peer: ReachPeer, root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Reach/RemoteJobs")) { self.peer = peer; self.root = root; self.connection = ReachServiceConnection(peer: peer) }
    private struct Failure: LocalizedError { var errorDescription: String?; init(_ value: String) { errorDescription = value } }
    private var folder: URL? { host.map { root.appendingPathComponent($0) } }
    private func persist<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try encoder.encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func authenticated() {
        disconnected()
        guard let identity = peer.remoteIdentity else { return }
        host = SavedMac.fingerprint(identity)
        job = nil; result = nil; models = []; history = []; references = []; authorized = false
        request = folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent("pending.json")) }.flatMap { try? decoder.decode(ReachGenerationRequest.self, from: $0) }
        message = peer.supportsServices ? "Ready. Request access to Stud0Gen on your Mac." : "Update Reach on your Mac to use app services."
        if requested { Task { await self.refresh() } }
    }
    public func disconnected() {
        connection.disconnected()
        authorized = false
    }
    public func receive(_ response: ReachServiceResponse) { connection.receive(response) }
    private func rpc<T: Encodable, R: Decodable>(_ operation: String, _ body: T, as: R.Type) async throws -> R {
        try await connection.request(operation, body, as: R.self)
    }
    public func refresh() async {
        requested = true
        guard !working else { return }
        working = true; defer { working = false }
        do {
            let access = try await rpc("access", ReachServiceAccess(scopes: []), as: ReachServiceAccess.self)
            authorized = Set(access.scopes).isSuperset(of: ReachServiceScope.allCases)
            guard authorized else { message = "Open Reach on your Mac and approve Stud0Gen access, then refresh."; return }
            models = try await rpc("models", ReachServiceAccess(scopes: []), as: [ReachRemoteModel].self)
            message = "Connected to Stud0Gen on your Mac."
            if let request { await observe(request.id) }
            history = try await rpc("jobs", ReachServiceAccess(scopes: []), as: [ReachRemoteJobSummary].self)
            references = try await rpc("references", ReachServiceAccess(scopes: []), as: [ReachReferenceInfo].self)
        } catch { message = error.localizedDescription }
    }
    public func poll() async {
        if requested && !authorized && peer.connected && !working { await refresh(); return }
        guard !working, authorized, peer.connected, let request, job?.isTerminal != true else { return }
        working = true; defer { working = false }
        await observe(request.id)
    }
    private func observe(_ id: UUID) async {
        do {
            job = try await rpc("status", ReachJobID(id), as: ReachRemoteJob.self)
            if let request, let job {
                history.removeAll { $0.id == request.id }; history.insert(ReachRemoteJobSummary(request: request, job: job), at: 0)
            }
        }
        catch { message = error.localizedDescription }
    }
    public func generate(_ value: ReachGenerationRequest, reference: Data?) async {
        guard !working, let folder else { return }
        working = true; defer { working = false }
        do {
            // Persist intent before any upload/submission. Resume never generates a new UUID.
            guard request == nil || request?.id == value.id || job?.isTerminal == true else { throw Failure("Resume or finish the existing job before starting another.") }
            if let reference {
                guard reference.count <= 20 * 1024 * 1024 else { throw Failure("Reference must be at most 20 MB.") }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try reference.write(to: folder.appendingPathComponent("reference-\(value.id.uuidString).png"), options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: folder.appendingPathComponent("reference-\(value.id.uuidString).png").path)
            }
            try persist(value, to: folder.appendingPathComponent("pending.json"))
            request = value; result = nil
            // Check the authoritative job first: a completed job can be resumed even
            // after its staged reference has expired or been explicitly deleted.
            if let existing = try? await rpc("status", ReachJobID(value.id), as: ReachRemoteJob.self), existing.state != "Pending" {
                job = existing; message = "Recovered the existing Mac job."; return
            }
            if let referenceID = value.referenceID {
                let saved = folder.appendingPathComponent("reference-\(value.id.uuidString).png")
                let legacy = folder.appendingPathComponent("reference.png")
                let bytes = try Data(contentsOf: FileManager.default.fileExists(atPath: saved.path) ? saved : legacy)
                try await transfers.uploadReference(id: referenceID, png: bytes) { offset, total in
                    self.message = "Uploading reference: \(offset * 100 / total)%"
                }
            }
            job = try await rpc("submit", value, as: ReachRemoteJob.self)
            message = "Job submitted. Generation continues on your Mac if you disconnect."
        } catch { message = error.localizedDescription }
    }
    public func resume() async {
        guard let request else { return }; await generate(request, reference: nil)
    }
    public func cancel() async {
        guard !working, let request else { return }
        working = true; defer { working = false }
        do { job = try await rpc("cancel", ReachJobID(request.id), as: ReachRemoteJob.self); message = "Cancellation requested on your Mac." }
        catch { message = error.localizedDescription }
    }
    public func clearPendingRequest() {
        guard !working, job == nil else { return }
        request = nil; result = nil
        if let folder { try? FileManager.default.removeItem(at: folder.appendingPathComponent("pending.json")) }
    }
    public func newJob() {
        guard !working else { return }
        request = nil; job = nil; result = nil
        if let folder { try? FileManager.default.removeItem(at: folder.appendingPathComponent("pending.json")) }
    }
    public func selectJob(_ summary: ReachRemoteJobSummary) {
        guard !working, let folder else { return }
        do {
            try persist(summary.request, to: folder.appendingPathComponent("pending.json"))
            request = summary.request; job = summary.job; result = nil
            if let ext = summary.job.resultExtension, ["png", "mp4"].contains(ext) {
                let url = folder.appendingPathComponent("\(summary.id.uuidString).\(ext)")
                if FileManager.default.fileExists(atPath: url.path) { result = url }
            }
        } catch { message = "Could not save the selected job on this device." }
    }
    public func deleteReference(_ id: UUID) async {
        guard !working else { return }
        working = true; defer { working = false }
        do {
            references = try await rpc("deleteReference", ReachJobID(id), as: [ReachReferenceInfo].self)
            message = "Staged reference removed. Original job files remain on your Mac."
        } catch { message = error.localizedDescription }
    }
    public func download() async {
        guard !working, let job, job.hasResult, let ext = job.resultExtension, ["png", "mp4"].contains(ext), let folder else { return }
        working = true; defer { working = false }
        do {
            let destination = folder.appendingPathComponent("\(job.id.uuidString).\(ext)")
            try await transfers.downloadResult(id: job.id, to: destination) { offset, total in
                self.message = "Downloading: \(offset * 100 / max(1, total))%"
            }
            result = destination; message = "Result saved on this device. The original remains on your Mac."
        } catch { message = error.localizedDescription }
    }
}
