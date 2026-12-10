import Foundation

public enum ReachServiceScope: String, Codable, CaseIterable, Sendable {
    case catalog, generate, jobs, upload, download
}
/// Versioned, bounded RPC. UUID is the response correlation ID, not the job ID.
public struct ReachServiceRequest: Codable, Sendable {
    public var id: UUID
    public var service = "stud0gen"
    public var version = 1
    public var operation: String
    public var body: Data
    public init(id: UUID = UUID(), operation: String, body: Data = Data()) {
        self.id = id; self.operation = operation; self.body = body
    }
    public var scope: ReachServiceScope? {
        switch operation {
        case "models": return .catalog
        case "submit": return .generate
        case "status", "cancel", "jobs": return .jobs
        case "upload", "references", "deleteReference": return .upload
        case "download": return .download
        default: return nil
        }
    }
    public var isValid: Bool {
        version == 1 && service == "stud0gen" && (scope != nil || operation == "access") && body.count <= 400_000
    }
}
public struct ReachServiceResponse: Codable, Sendable {
    public var id: UUID
    public var body: Data
    public var error: String?
    public init(id: UUID, body: Data = Data(), error: String? = nil) { self.id = id; self.body = body; self.error = error }
}
public struct ReachServiceAccess: Codable, Sendable {
    public var scopes: [ReachServiceScope]
    public init(scopes: [ReachServiceScope]) { self.scopes = scopes }
}
public struct ReachGenerationRequest: Codable, Sendable {
    public var id: UUID
    public var modelID: String
    public var prompt: String
    public var negativePrompt: String
    public var width: Int?
    public var height: Int?
    public var frames: Int?
    public var steps: Int?
    public var guidance: Double?
    public var seed: UInt32?
    public var referenceID: UUID?
    public init(id: UUID = UUID(), modelID: String, prompt: String, negativePrompt: String = "", width: Int? = nil, height: Int? = nil, frames: Int? = nil, steps: Int? = nil, guidance: Double? = nil, seed: UInt32? = nil, referenceID: UUID? = nil) {
        self.id = id; self.modelID = modelID; self.prompt = prompt; self.negativePrompt = negativePrompt
        self.width = width; self.height = height; self.frames = frames; self.steps = steps; self.guidance = guidance; self.seed = seed; self.referenceID = referenceID
    }
}
public struct ReachRemoteModel: Codable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var mediaKind: String
    public var supportsInputImage: Bool
    public var defaultWidth: Int
    public var defaultHeight: Int
    public var defaultFrames: Int
    public var defaultSteps: Int
    public var defaultGuidance: Double
}
public struct ReachRemoteJob: Codable, Sendable {
    public var id: UUID
    public var state: String
    public var detail: String
    public var elapsed: Double?
    public var queuePosition: Int?
    public var hasResult: Bool
    public var resultExtension: String?
    public var isTerminal: Bool { ["Completed", "Failed", "Rejected", "Cancelled", "Interrupted", "Preview failed", "Imported"].contains(state) }
    public init(id: UUID, state: String, detail: String, elapsed: Double? = nil, queuePosition: Int? = nil, hasResult: Bool = false, resultExtension: String? = nil) {
        self.id = id; self.state = state; self.detail = detail; self.elapsed = elapsed; self.queuePosition = queuePosition; self.hasResult = hasResult; self.resultExtension = resultExtension
    }
}
public struct ReachJobID: Codable, Sendable {
    public var id: UUID
    public init(_ id: UUID) { self.id = id }
}
public struct ReachUploadChunk: Codable, Sendable {
    public var id: UUID
    public var offset: Int
    public var total: Int
    public var sha256: String
    public var data: Data
    public init(id: UUID, offset: Int, total: Int, sha256: String, data: Data) {
        self.id = id; self.offset = offset; self.total = total; self.sha256 = sha256; self.data = data
    }
}
public struct ReachTransferReceipt: Codable, Sendable {
    public var offset: Int
    public var complete: Bool
    public init(offset: Int, complete: Bool) { self.offset = offset; self.complete = complete }
}
public struct ReachDownloadRequest: Codable, Sendable {
    public var id: UUID
    public var offset: Int
    public init(id: UUID, offset: Int) { self.id = id; self.offset = offset }
}
public struct ReachDownloadChunk: Codable, Sendable {
    public var offset: Int
    public var total: Int
    public var data: Data
    public var sha256: String
    public init(offset: Int, total: Int, data: Data, sha256: String) { self.offset = offset; self.total = total; self.data = data; self.sha256 = sha256 }
}

public struct ReachRemoteJobSummary: Codable, Identifiable, Sendable {
    public var request: ReachGenerationRequest
    public var job: ReachRemoteJob
    public var id: UUID { request.id }
    public init(request: ReachGenerationRequest, job: ReachRemoteJob) { self.request = request; self.job = job }
}
public struct ReachReferenceInfo: Codable, Identifiable, Sendable {
    public var id: UUID
    public var bytes: Int
    public var complete: Bool
    public var inUse: Bool
    public init(id: UUID, bytes: Int, complete: Bool, inUse: Bool) { self.id = id; self.bytes = bytes; self.complete = complete; self.inUse = inUse }
}
