import Foundation
import CryptoKit
import ImageIO
#if canImport(ReachKit)
import ReachKit
#endif

struct ReachServiceFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}
/// This adapter never owns inference or writes Stud0Gen history.
@MainActor final class Stud0GenService: ObservableObject {
    @Published private(set) var pendingDevice: String?
    private var pendingIdentity: Data?
    private let grants: ReachServiceGrants
    private let root: URL
    private let helper: URL
    private let library: URL?
    private var busy = false
    private var resultDigests: [URL: (size: Int, modified: Date?, digest: String)] = [:]
    private let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()
    private let decoder = JSONDecoder()
    private struct Receipt: Codable { var owner: String; var request: ReachGenerationRequest; var digest: String; var terminal: Bool? }
    private struct Upload: Codable { var total: Int; var sha256: String }
    private struct Status: Decodable {
        var id: UUID; var state: String; var detail: String; var elapsed: Double?; var queuePosition: Int?; var output: String?
    }
    init(root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Reach/Services/Stud0Gen"), helper: URL = URL(fileURLWithPath: "/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl"), library: URL? = nil, grants: ReachServiceGrants = ReachServiceGrants()) {
        self.root = root; self.helper = helper; self.library = library; self.grants = grants
    }
    func approve() throws {
        guard let identity = pendingIdentity else { return }
        try grants.set(Set(ReachServiceScope.allCases), for: identity)
        pendingIdentity = nil; pendingDevice = nil
    }
    func revokeAll() throws { try grants.revokeAll(); pendingIdentity = nil; pendingDevice = nil }
    @Published private(set) var referenceStorage = ""
    #if REACH_TESTING
    var fault: ((String) -> Void)?
    #endif
    private func checkpoint(_ point: String) {
        #if REACH_TESTING
        fault?(point)
        #endif
    }
    func disconnected() { pendingIdentity = nil; pendingDevice = nil }
    private func directory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try directory(url.deletingLastPathComponent())
        try encoder.encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    private func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private func receiptURL(_ id: UUID) -> URL { root.appendingPathComponent("jobs/\(id.uuidString).json") }
    private func owned(_ id: UUID, _ owner: String) throws -> Receipt {
        guard let data = try? Data(contentsOf: receiptURL(id)), let receipt = try? decoder.decode(Receipt.self, from: data), receipt.owner == owner else { throw ReachServiceFailure("No job with this ID belongs to this device.") }
        return receipt
    }
    private func reference(_ id: UUID, _ owner: String) -> URL { root.appendingPathComponent("references/\(owner)/\(id.uuidString).png") }
    private func call(_ args: [String]) async throws -> Data {
        let helper = helper; let library = library
        return try await Task.detached {
            let process = Process(); process.executableURL = helper
            process.arguments = args + (library.map { ["--library", $0.path] } ?? [])
            let pipe = Pipe(); process.standardOutput = pipe; process.standardError = pipe
            try process.run()
            // Commands return receipts immediately. A wedged helper must not hold the service forever.
            let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: deadline)
            defer { deadline.cancel() }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, data.count <= 400_000 else {
                // Helper failures can contain absolute local paths; do not relay raw stderr.
                throw ReachServiceFailure("Stud0Gen could not complete this request. Check the Mac app and local engine setup.")
            }
            return data
        }.value
    }
    /// Namespace backend UUIDs by verified identity so a supplied client UUID cannot
    /// claim a pre-existing local job or another device's job in Stud0Gen.
    private func backendID(_ id: UUID, owner: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(("Reach.stud0gen.v1|" + owner + "|" + id.uuidString).utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
    private func status(_ id: UUID, owner: String) async throws -> Status {
        var value = try decoder.decode(Status.self, from: await call(["status", backendID(id, owner: owner).uuidString]))
        value.id = id
        if publicStatus(value).isTerminal, var receipt = try? owned(id, owner), receipt.terminal != true {
            receipt.terminal = true; try write(receipt, to: receiptURL(id))
        }
        return value
    }
    private func publicStatus(_ status: Status) -> ReachRemoteJob {
        // Engine details can include library/model paths. Expose progress text only when path-free.
        let detail = (status.detail.range(of: #"(^|\s)/[^\s]"#, options: .regularExpression) != nil || status.detail.contains("file://")) ? "See Stud0Gen on your Mac for details." : String(status.detail.prefix(2048))
        let ext = status.output.map { URL(fileURLWithPath: $0).pathExtension.lowercased() }
        let result = status.state == "Completed" && ["png", "mp4"].contains(ext ?? "")
        return ReachRemoteJob(id: status.id, state: status.state, detail: detail, elapsed: status.elapsed, queuePosition: status.queuePosition, hasResult: result, resultExtension: result ? ext : nil)
    }
    func handle(_ request: ReachServiceRequest, identity: Data, name: String) async -> ReachServiceResponse {
        do {
            guard request.isValid, identity.count == 32 else { throw ReachServiceFailure("Unsupported service request.") }
            let scopes = grants.scopes(for: identity)
            if request.operation == "access" {
                if scopes.isEmpty { pendingIdentity = identity; pendingDevice = name }
                return ReachServiceResponse(id: request.id, body: try encoder.encode(ReachServiceAccess(scopes: Array(scopes))))
            }
            guard let scope = request.scope, scopes.contains(scope) else { throw ReachServiceFailure("Approve Stud0Gen access in Reach on your Mac.") }
            guard !busy else { throw ReachServiceFailure("Service is busy. Try again.") }
            busy = true; defer { busy = false }
            let owner = SavedMac.fingerprint(identity)
            let body: Data
            switch request.operation {
            case "models":
                let models = try decoder.decode([ReachRemoteModel].self, from: await call(["models"]))
                body = try encoder.encode(models)
            case "jobs":
                let receipts = try ownedReceipts(owner).sorted { $0.1 > $1.1 }.prefix(20).map(\.0)
                var jobs = [ReachRemoteJobSummary]()
                for receipt in receipts {
                    let value = (try? await status(receipt.request.id, owner: owner)).map(publicStatus) ?? ReachRemoteJob(id: receipt.request.id, state: "Pending", detail: "Resume to recover submission on your Mac.")
                    jobs.append(ReachRemoteJobSummary(request: receipt.request, job: value))
                }
                // Prompts can be long; trim the list to the bounded response envelope.
                while try encoder.encode(jobs).count > 390_000 { jobs.removeLast() }
                body = try encoder.encode(jobs)
            case "references": body = try encoder.encode(referenceInventory(owner: owner))
            case "deleteReference":
                let id = try decoder.decode(ReachJobID.self, from: request.body).id
                guard !pinnedReferences(owner).contains(id) else { throw ReachServiceFailure("This reference is needed by an unfinished job. Finish or cancel that job first.") }
                try removeReference(id, owner: owner)
                body = try encoder.encode(referenceInventory(owner: owner))
            case "submit":
                let job = try decoder.decode(ReachGenerationRequest.self, from: request.body)
                guard job.prompt.utf8.count <= 16_000, job.negativePrompt.utf8.count <= 16_000, job.modelID.utf8.count <= 256 else { throw ReachServiceFailure("Generation request is too large.") }
                let digest = hash(try encoder.encode(job))
                if FileManager.default.fileExists(atPath: receiptURL(job.id).path) {
                    let receipt = try owned(job.id, owner)
                    guard receipt.digest == digest else { throw ReachServiceFailure("This job ID already has different settings. Create a new job.") }
                    if let previous = try? await status(job.id, owner: owner) {
                        guard grants.scopes(for: identity).contains(.generate) else { throw ReachServiceFailure("Stud0Gen access was revoked.") }
                        return ReachServiceResponse(id: request.id, body: try encoder.encode(publicStatus(previous)))
                    }
                }
                var payload = try JSONSerialization.jsonObject(with: encoder.encode(job)) as! [String: Any]
                payload.removeValue(forKey: "referenceID")
                payload["id"] = backendID(job.id, owner: owner).uuidString
                if let id = job.referenceID {
                    guard scopes.contains(.upload) else { throw ReachServiceFailure("Reference access has been revoked.") }
                    let url = reference(id, owner)
                    guard FileManager.default.fileExists(atPath: url.path) else { throw ReachServiceFailure("Finish uploading the reference first.") }
                    payload["inputImage"] = url.path
                }
                guard grants.scopes(for: identity).contains(.generate) else { throw ReachServiceFailure("Stud0Gen access was revoked.") }
                // Write-ahead receipt: a crash after submission recovers using this exact UUID.
                checkpoint("beforeReceipt")
                try write(Receipt(owner: owner, request: job, digest: digest), to: receiptURL(job.id))
                checkpoint("afterReceipt")
                let path = root.appendingPathComponent("requests/\(job.id.uuidString).json")
                try directory(path.deletingLastPathComponent())
                try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]).write(to: path, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
                defer { try? FileManager.default.removeItem(at: path) }
                checkpoint("afterRequest")
                checkpoint("beforeSubmit")
                _ = try await call(["generate", "--request", path.path])
                checkpoint("afterSubmit")
                body = try encoder.encode(publicStatus(try await status(job.id, owner: owner)))
            case "status", "cancel":
                let id = try decoder.decode(ReachJobID.self, from: request.body).id
                _ = try owned(id, owner)
                if request.operation == "cancel" { _ = try await call(["cancel", backendID(id, owner: owner).uuidString]) }
                body = try encoder.encode(publicStatus(try await status(id, owner: owner)))
            case "upload": body = try upload(decoder.decode(ReachUploadChunk.self, from: request.body), owner: owner)
            case "download":
                let download = try decoder.decode(ReachDownloadRequest.self, from: request.body)
                _ = try owned(download.id, owner)
                let state = try await status(download.id, owner: owner)
                guard publicStatus(state).hasResult, let output = state.output else { throw ReachServiceFailure("This job has no completed result.") }
                struct Doctor: Decodable { var library: String }
                let doctor = try decoder.decode(Doctor.self, from: await call(["doctor"]))
                let base = URL(fileURLWithPath: doctor.library).resolvingSymlinksInPath().path + "/"
                let url = URL(fileURLWithPath: output).resolvingSymlinksInPath()
                guard url.path.hasPrefix(base) else { throw ReachServiceFailure("Result is outside the Stud0Gen library.") }
                let file = try FileHandle(forReadingFrom: url); defer { try? file.close() }
                let size = try file.seekToEnd()
                guard size <= 512 * 1024 * 1024, download.offset >= 0, download.offset <= Int(size) else { throw ReachServiceFailure("Invalid result offset or result too large.") }
                let modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                let digest: String
                if let cached = resultDigests[url], cached.size == Int(size), cached.modified == modified { digest = cached.digest }
                else {
                    digest = try await Task.detached {
                        let reader = try FileHandle(forReadingFrom: url); defer { try? reader.close() }
                        var hash = SHA256()
                        while let bytes = try reader.read(upToCount: 1024 * 1024), !bytes.isEmpty { hash.update(data: bytes) }
                        return hash.finalize().map { String(format: "%02x", $0) }.joined()
                    }.value
                    if resultDigests.count >= 32 { resultDigests.removeAll() }
                    resultDigests[url] = (Int(size), modified, digest)
                }
                try file.seek(toOffset: UInt64(download.offset))
                let bytes = try file.read(upToCount: 256 * 1024) ?? Data()
                body = try encoder.encode(ReachDownloadChunk(offset: download.offset, total: Int(size), data: bytes, sha256: digest))
            default: throw ReachServiceFailure("Unsupported operation.")
            }
            // A grant may have been revoked while the helper was running.
            guard grants.scopes(for: identity).contains(scope) else { throw ReachServiceFailure("Stud0Gen access was revoked.") }
            checkpoint("beforeReply")
            return ReachServiceResponse(id: request.id, body: body)
        } catch {
            let message = (error as? ReachServiceFailure)?.message ?? "Invalid service request. Check Stud0Gen on your Mac."
            return ReachServiceResponse(id: request.id, error: message)
        }
    }
    private func upload(_ chunk: ReachUploadChunk, owner: String) throws -> Data {
        guard chunk.total > 0, chunk.total <= 20 * 1024 * 1024, chunk.offset >= 0,
              chunk.offset <= chunk.total, chunk.data.count <= 256 * 1024,
              chunk.data.count <= chunk.total - chunk.offset, chunk.sha256.count == 64,
              chunk.sha256.allSatisfy({ $0.isHexDigit }) else { throw ReachServiceFailure("Invalid reference chunk.") }
        let final = reference(chunk.id, owner); let part = final.appendingPathExtension("part"); let metadata = final.appendingPathExtension("json")
        try directory(final.deletingLastPathComponent())
        try expireReferences(owner: owner)
        if FileManager.default.fileExists(atPath: final.path) {
            guard hash(try Data(contentsOf: final)) == chunk.sha256 else { throw ReachServiceFailure("Reference ID has different content.") }
            return try encoder.encode(ReachTransferReceipt(offset: chunk.total, complete: true))
        }
        if let data = try? Data(contentsOf: metadata) {
            let previous = try decoder.decode(Upload.self, from: data)
            guard previous.total == chunk.total, previous.sha256 == chunk.sha256 else { throw ReachServiceFailure("Reference metadata changed.") }
        } else {
            let entries = try FileManager.default.contentsOfDirectory(at: final.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            guard entries.filter({ $0.pathExtension == "json" }).count < 16 else { throw ReachServiceFailure("Reference quota reached on this Mac.") }
            try write(Upload(total: chunk.total, sha256: chunk.sha256), to: metadata)
            FileManager.default.createFile(atPath: part.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let file = try FileHandle(forUpdating: part); defer { try? file.close() }
        let offset = Int(try file.seekToEnd())
        if chunk.offset == offset { try file.write(contentsOf: chunk.data) }
        else if chunk.offset < offset, chunk.offset + chunk.data.count <= offset {
            try file.seek(toOffset: UInt64(chunk.offset))
            guard try file.read(upToCount: chunk.data.count) == chunk.data else { throw ReachServiceFailure("Reference retry content changed.") }
        } else { return try encoder.encode(ReachTransferReceipt(offset: offset, complete: false)) }
        let count = Int(try file.seekToEnd())
        if count == chunk.total {
            try file.synchronize()
            let data = try Data(contentsOf: part)
            guard hash(data) == chunk.sha256, let image = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(image) == 1,
                  let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 8192, height <= 8192, width * height <= 33_554_432 else {
                try? FileManager.default.removeItem(at: part); try? FileManager.default.removeItem(at: metadata)
                throw ReachServiceFailure("Reference must be a valid image with matching checksum and bounded dimensions.")
            }
            try FileManager.default.moveItem(at: part, to: final)
        }
        return try encoder.encode(ReachTransferReceipt(offset: count, complete: count == chunk.total))
    }
    private func ownedReceipts(_ owner: String) throws -> [(Receipt, Date)] {
        let folder = root.appendingPathComponent("jobs")
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]).compactMap { url in
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url), let receipt = try? decoder.decode(Receipt.self, from: data), receipt.owner == owner else { return nil }
            return (receipt, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }
    }
    private func pinnedReferences(_ owner: String) -> Set<UUID> {
        Set(((try? ownedReceipts(owner)) ?? []).compactMap { $0.0.terminal == true ? nil : $0.0.request.referenceID })
    }
    private func referenceInventory(owner: String) throws -> [ReachReferenceInfo] {
        let folder = root.appendingPathComponent("references/\(owner)")
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let pinned = pinnedReferences(owner)
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).compactMap { url in
            guard url.pathExtension == "json", let id = UUID(uuidString: url.deletingPathExtension().deletingPathExtension().lastPathComponent) else { return nil }
            let final = reference(id, owner); let complete = FileManager.default.fileExists(atPath: final.path)
            let file = complete ? final : final.appendingPathExtension("part")
            let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return ReachReferenceInfo(id: id, bytes: bytes, complete: complete, inUse: pinned.contains(id))
        }.sorted { $0.id.uuidString < $1.id.uuidString }
    }
    private func removeReference(_ id: UUID, owner: String) throws {
        let final = reference(id, owner)
        for url in [final, final.appendingPathExtension("part"), final.appendingPathExtension("json")] {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
    }
    private func expireReferences(owner: String, now: Date = Date()) throws {
        let pinned = pinnedReferences(owner)
        for info in try referenceInventory(owner: owner) where !pinned.contains(info.id) {
            let final = reference(info.id, owner)
            let metadata = final.appendingPathExtension("json")
            let created = try metadata.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? now
            if now.timeIntervalSince(created) > (info.complete ? 7 * 86400 : 86400) { try removeReference(info.id, owner: owner) }
        }
    }
    func cleanExpiredReferences() throws {
        let folder = root.appendingPathComponent("references")
        guard FileManager.default.fileExists(atPath: folder.path) else { referenceStorage = "No staged references."; return }
        let owners = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.count == 64 && $0.lastPathComponent.allSatisfy(\.isHexDigit) }
        for owner in owners { try expireReferences(owner: owner.lastPathComponent) }
        let infos = try owners.flatMap { try referenceInventory(owner: $0.lastPathComponent) }
        referenceStorage = "\(infos.count) staged references · \(ByteCountFormatter.string(fromByteCount: Int64(infos.reduce(0) { $0 + $1.bytes }), countStyle: .file))"
    }
}
