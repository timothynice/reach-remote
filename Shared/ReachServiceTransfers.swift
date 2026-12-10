import Foundation
import CryptoKit

/// Chunked, integrity-checked Stud0Gen reference/result transfers without product UI.
/// Own one instance per connection and serialize writes to each destination URL.
@MainActor public final class ReachServiceTransfers {
    public static let chunkBytes = 256 * 1024
    public static let maximumReferenceBytes = 20 * 1024 * 1024
    public static let maximumResultBytes = 512 * 1024 * 1024
    public enum Failure: LocalizedError {
        case invalidUpload, invalidDownload, checksum, busy
        public var errorDescription: String? {
            switch self {
            case .invalidUpload: return "Invalid reference upload. Use a PNG image under 20 MB."
            case .invalidDownload: return "Invalid result transfer."
            case .checksum: return "Result checksum mismatch. Download again."
            case .busy: return "A file transfer is already in progress."
            }
        }
    }
    private let connection: ReachServiceConnection
    private var busy = false
    public init(connection: ReachServiceConnection) { self.connection = connection }
    /// Reuse the same reference ID and bytes after interruption. The host returns
    /// its acknowledged offset; repeated chunks do not create another reference.
    public func uploadReference(id: UUID, png: Data, progress: (Int, Int) -> Void = { _, _ in }) async throws {
        guard !busy else { throw Failure.busy }
        guard !png.isEmpty, png.count <= Self.maximumReferenceBytes else { throw Failure.invalidUpload }
        guard let host = connection.hostID else { throw ReachServiceConnection.Failure.unavailable }
        busy = true; defer { busy = false }
        let digest = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        var offset = 0
        while offset < png.count {
            try Task.checkCancellation()
            guard connection.hostID == host else { throw ReachServiceConnection.Failure.disconnected }
            let part = png.subdata(in: offset..<min(png.count, offset + Self.chunkBytes))
            let receipt = try await connection.request("upload", ReachUploadChunk(id: id, offset: offset,
                total: png.count, sha256: digest, data: part), as: ReachTransferReceipt.self)
            guard receipt.offset > offset, receipt.offset <= png.count,
                  receipt.complete == (receipt.offset == png.count) else { throw Failure.invalidUpload }
            offset = receipt.offset; progress(offset, png.count)
        }
    }
    /// The caller supplies an app-local destination, scoped to authenticated host
    /// and job ID. A .part file survives interruption; only verified bytes replace
    /// the destination. Cancelling the Task never cancels Mac generation.
    @discardableResult public func downloadResult(id: UUID, to destination: URL,
        progress: (Int, Int) -> Void = { _, _ in }) async throws -> URL {
        guard !busy else { throw Failure.busy }
        guard destination.isFileURL else { throw Failure.invalidDownload }
        guard let host = connection.hostID else { throw ReachServiceConnection.Failure.unavailable }
        busy = true; defer { busy = false }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let partial = destination.appendingPathExtension("part")
        if !FileManager.default.fileExists(atPath: partial.path) {
            guard FileManager.default.createFile(atPath: partial.path, contents: nil,
                attributes: [.posixPermissions: 0o600]) else { throw Failure.invalidDownload }
        }
        let file = try FileHandle(forUpdating: partial); defer { try? file.close() }
        var offset = Int(try file.seekToEnd())
        var expectedHash: String?
        var expectedTotal: Int?
        while true {
            try Task.checkCancellation()
            guard connection.hostID == host else { throw ReachServiceConnection.Failure.disconnected }
            let chunk = try await connection.request("download", ReachDownloadRequest(id: id, offset: offset), as: ReachDownloadChunk.self)
            guard chunk.offset == offset, chunk.total >= offset, chunk.total <= Self.maximumResultBytes,
                  chunk.data.count <= Self.chunkBytes, chunk.data.count <= chunk.total - offset,
                  expectedHash == nil || expectedHash == chunk.sha256,
                  expectedTotal == nil || expectedTotal == chunk.total,
                  !chunk.data.isEmpty || offset == chunk.total else { throw Failure.invalidDownload }
            expectedHash = chunk.sha256; expectedTotal = chunk.total
            try file.write(contentsOf: chunk.data); offset += chunk.data.count
            progress(offset, chunk.total)
            if offset == chunk.total { break }
        }
        try Task.checkCancellation()
        try file.synchronize(); try file.seek(toOffset: 0)
        var digest = SHA256()
        while let bytes = try file.read(upToCount: 1024 * 1024), !bytes.isEmpty { digest.update(data: bytes) }
        guard digest.finalize().map({ String(format: "%02x", $0) }).joined() == expectedHash else {
            try? FileManager.default.removeItem(at: partial)
            throw Failure.checksum
        }
        try Task.checkCancellation()
        guard connection.hostID == host else { throw ReachServiceConnection.Failure.disconnected }
        try file.close()
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: partial)
        } else { try FileManager.default.moveItem(at: partial, to: destination) }
        return destination
    }
}
