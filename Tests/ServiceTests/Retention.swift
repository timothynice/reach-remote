import Foundation
import CryptoKit

extension ServiceTests {
    @MainActor static func retention(_ image: Data) async throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/retention-tests/\(UUID().uuidString)")
        let namespace = "reach.retention.tests." + UUID().uuidString
        let grants = ReachServiceGrants(namespace: namespace), identity = Data(repeating: 7, count: 32)
        try grants.set(Set(ReachServiceScope.allCases), for: identity)
        defer { try? ReachIdentityStore(namespace: namespace).deleteAll() }
        let adapter = Stud0GenService(root: root, helper: URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Tests/ServiceTests/helper.py"), library: root.appendingPathComponent("library"), grants: grants)
        let owner = SavedMac.fingerprint(identity), id = UUID()
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        for offset in stride(from: 0, to: image.count, by: 200_000) {
            let chunk = ReachUploadChunk(id: id, offset: offset, total: image.count, sha256: hash, data: image.subdata(in: offset..<min(image.count, offset + 200_000)))
            let response = await adapter.handle(.init(operation: "upload", body: try JSONEncoder().encode(chunk)), identity: identity, name: "Retention fixture")
            try check(response.error == nil, "Reference retention fixture upload")
        }
        let job = ReachGenerationRequest(modelID: "flux2-klein", prompt: "Hold reference fixture", referenceID: id)
        let submit = await adapter.handle(.init(operation: "submit", body: try JSONEncoder().encode(job)), identity: identity, name: "Retention fixture")
        try check(submit.error == nil, "Queued native reference remains pinned")
        let remove = await adapter.handle(.init(operation: "deleteReference", body: try JSONEncoder().encode(ReachJobID(id))), identity: identity, name: "Retention fixture")
        try check(remove.error != nil, "Cannot remove a reference needed by an unfinished job")
        let folder = root.appendingPathComponent("references/\(owner)")
        let file = folder.appendingPathComponent("\(id.uuidString).png")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-8 * 86400)], ofItemAtPath: file.appendingPathExtension("json").path)
        try adapter.cleanExpiredReferences()
        try check(FileManager.default.fileExists(atPath: file.path), "Expiry never removes a pinned reference")
        let cancel = await adapter.handle(.init(operation: "cancel", body: try JSONEncoder().encode(ReachJobID(job.id))), identity: identity, name: "Retention fixture")
        try check(cancel.error == nil, "Cancel reference-owning job")
        try adapter.cleanExpiredReferences()
        try check(!FileManager.default.fileExists(atPath: file.path), "Terminal unpinned reference expires after seven days")
        for _ in 0..<16 {
            let chunk = ReachUploadChunk(id: UUID(), offset: 0, total: 2, sha256: String(repeating: "0", count: 64), data: Data())
            let response = await adapter.handle(.init(operation: "upload", body: try JSONEncoder().encode(chunk)), identity: identity, name: "Retention fixture")
            try check(response.error == nil, "Bounded staged upload admitted")
        }
        let extra = ReachUploadChunk(id: UUID(), offset: 0, total: 2, sha256: String(repeating: "0", count: 64), data: Data())
        let overQuota = await adapter.handle(.init(operation: "upload", body: try JSONEncoder().encode(extra)), identity: identity, name: "Retention fixture")
        try check(overQuota.error != nil, "Seventeenth staged reference exceeds device quota")
        for metadata in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where metadata.pathExtension == "json" {
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-2 * 86400)], ofItemAtPath: metadata.path)
        }
        try adapter.cleanExpiredReferences()
        let inventory = await adapter.handle(.init(operation: "references"), identity: identity, name: "Retention fixture")
        try check(try JSONDecoder().decode([ReachReferenceInfo].self, from: inventory.body).isEmpty, "Abandoned partial uploads expire and reclaim quota")
    }
}
