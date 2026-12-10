import Foundation
import CryptoKit
import AppKit
import Security

@main struct ServiceTests {
    struct Failure: Error { let description: String }
    @MainActor static func check(_ value: Bool, _ name: String) throws {
        guard value else { throw Failure(description: name) }; print("PASS: \(name)")
    }
    @MainActor static func wait(_ label: String, seconds: Double = 12, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() { guard Date() < deadline else { throw Failure(description: "Timeout: \(label)") }; try await Task.sleep(for: .milliseconds(30)) }
    }
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--crash-worker") { try await crashWorker(CommandLine.arguments); return }
        let live = CommandLine.arguments.contains("--live")
        let relayIndex = CommandLine.arguments.firstIndex(of: "--relay-port")
        let relayPort = relayIndex.map { CommandLine.arguments[$0 + 1] }
        let session: URLSession
        if let index = CommandLine.arguments.firstIndex(of: "--relay-cert") {
            session = URLSession(configuration: .ephemeral, delegate: LocalCertificatePin(try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[index + 1]))), delegateQueue: nil)
        } else { session = .shared }
        defer { if relayPort != nil { session.invalidateAndCancel() } }
        let relayURL = relayPort.flatMap { URL(string: "wss://127.0.0.1:\($0)/tunnel") }
        let room = ReachPeer.makeRelayRoom()
        if !live && relayPort == nil { try await crashRecovery() }
        let modelID: String
        if let index = CommandLine.arguments.firstIndex(of: "--model"), index + 1 < CommandLine.arguments.count { modelID = CommandLine.arguments[index+1] }
        else { modelID = "flux2-klein" }
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/service-tests/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let library: URL
        if live, let index = CommandLine.arguments.firstIndex(of: "--library") { library = URL(fileURLWithPath: CommandLine.arguments[index+1]) }
        else { library = root.appendingPathComponent("library") }
        let helper = URL(fileURLWithPath: live ? "/Applications/Stud0Gen.app/Contents/MacOS/Stud0GenControl" : FileManager.default.currentDirectoryPath + "/Tests/ServiceTests/helper.py")
        let namespace = "reach.service.tests." + UUID().uuidString
        let grants = ReachServiceGrants(namespace: namespace + ".grants")
        let host = ReachPeer(role: .host, name: "Service Test Mac", storageNamespace: namespace + ".host", relaySession: session)
        let phone = ReachPeer(role: .client, name: "Service Test Phone", storageNamespace: namespace + ".phone", relaySession: session)
        phone.serviceOnly = true
        let serviceRoot = root.appendingPathComponent("host")
        var adapter = Stud0GenService(root: serviceRoot, helper: helper, library: library, grants: grants)
        let client = ReachServiceClient(peer: phone, root: root.appendingPathComponent("phone"))
        phone.onMessage = { if case .serviceResponse(let response) = $0 { client.receive(response) } }
        phone.onAuthenticated = { client.authenticated() }
        phone.onDisconnected = { client.disconnected() }
        var dropAccessResponse = false
        var accessReplyLost = false
        var dropSubmitResponse = true
        var submittedButReplyLost = false
        var downloadCalls = 0
        var dropDownloadResponse = !live
        var downloadReplyLost = false
        host.onMessage = { message in
            guard case .serviceRequest(let request) = message, let identity = host.remoteIdentity else { return }
            Task {
                let response = await adapter.handle(request, identity: identity, name: host.remoteName)
                if request.operation == "access", dropAccessResponse { accessReplyLost = true; return }
                if request.operation == "submit", dropSubmitResponse, response.error == nil {
                    dropSubmitResponse = false; submittedButReplyLost = true; return
                }
                if request.operation == "download", response.error == nil {
                    downloadCalls += 1
                    if downloadCalls == 2, dropDownloadResponse { dropDownloadResponse = false; downloadReplyLost = true; return }
                }
                if host.connected, host.remoteIdentity == identity { host.send(.serviceResponse(response)) }
            }
        }
        defer {
            host.stopHosting(); phone.disconnect()
            for suffix in [".host", ".phone", ".grants"] { try? ReachIdentityStore(namespace: namespace + suffix).deleteAll() }
        }
        if relayURL == nil { host.startHosting(); try await wait("listener") { host.listeningPort != nil } }
        func connect() {
            if let relayURL {
                host.connectRelay(url: relayURL, room: room); phone.connectRelay(url: relayURL, room: room)
            } else { phone.connect(host: "127.0.0.1", port: host.listeningPort!) }
        }
        connect()
        try await wait("pair") { phone.requiresApproval && host.requiresApproval }
        try check(phone.pairingCode == host.pairingCode, "Existing pairing code agreement")
        host.approvePairing(); phone.approvePairing(); try await wait("connect") { phone.connected && host.connected }
        try check(host.remoteServiceOnly && phone.supportsServices, "Authenticated service-only negotiation")
        let identity = host.remoteIdentity!
        let denied = await adapter.handle(.init(operation: "models"), identity: identity, name: "Test")
        try check(denied.error != nil, "Pairing alone grants no service access")
        await client.refresh(); try check(!client.authorized && adapter.pendingDevice != nil, "Mac consent requested")
        try adapter.approve(); await client.refresh()
        try check(client.authorized && !client.models.isEmpty, "Scoped Mac catalog over encrypted TCP")
        let rawAccess = try await client.connection.access()
        try check(Set(rawAccess.scopes) == Set(ReachServiceScope.allCases), "UI-independent authorization API")
        do {
            let _: ReachServiceAccess = try await client.connection.request("unsupported", ReachServiceAccess(scopes: []), as: ReachServiceAccess.self)
            throw Failure(description: "Unsupported RPC was accepted")
        } catch ReachServiceConnection.Failure.invalidRequest {
            try check(true, "Public RPC rejects unsupported operations locally")
        }
        dropAccessResponse = true
        let cancelledCall = Task { try await client.connection.access() }
        try await wait("pending raw API response") { accessReplyLost }
        cancelledCall.cancel()
        do { _ = try await cancelledCall.value; throw Failure(description: "RPC task did not cancel") }
        catch is CancellationError { try check(true, "Cancelling public RPC releases its pending continuation") }
        dropAccessResponse = false
        _ = try await client.connection.access()
        try check(client.connection.hostID != nil, "Cancelled RPC leaves authenticated connection usable")
        let dimension = live ? 256 : 384
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: dimension, pixelsHigh: dimension, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        var noise: UInt64 = 734
        for y in 0..<dimension { for x in 0..<dimension {
            let index = y * image.bytesPerRow + x * 4
            for channel in 0..<3 {
                noise = noise &* 6364136223846793005 &+ 1
                image.bitmapData![index+channel] = live ? UInt8((x + y + channel * 50) % 256) : UInt8(truncatingIfNeeded: noise >> 32)
            }
            image.bitmapData![index+3] = 255
        } }
        if live {
            let canvas = CGContext(data: image.bitmapData, width: dimension, height: dimension, bitsPerComponent: 8, bytesPerRow: image.bytesPerRow, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            canvas.setFillColor(CGColor(red: 0.8, green: 0.7, blue: 0.55, alpha: 1)); canvas.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            canvas.setStrokeColor(CGColor(red: 0.1, green: 0.35, blue: 0.6, alpha: 1)); canvas.setLineWidth(12)
            canvas.strokeEllipse(in: CGRect(x: 174, y: 88, width: 53, height: 66))
            canvas.setFillColor(CGColor(red: 0.1, green: 0.35, blue: 0.6, alpha: 1)); canvas.fillEllipse(in: CGRect(x: 65, y: 63, width: 132, height: 112))
            canvas.move(to: CGPoint(x: 77, y: 112)); canvas.addLine(to: CGPoint(x: 30, y: 166)); canvas.addLine(to: CGPoint(x: 45, y: 173)); canvas.addLine(to: CGPoint(x: 98, y: 145)); canvas.closePath(); canvas.fillPath()
            canvas.fillEllipse(in: CGRect(x: 87, y: 164, width: 90, height: 14)); canvas.fillEllipse(in: CGRect(x: 124, y: 173, width: 17, height: 15))
        }
        let reference = image.representation(using: .png, properties: [:])!
        if !live && relayPort == nil { try await retention(reference) }
        let quality = CommandLine.arguments.contains("--quality")
        let request = ReachGenerationRequest(modelID: modelID, prompt: "A small blue ceramic teapot on a warm wooden table, soft daylight, still life", width: quality ? 512 : 256, height: quality ? 512 : 256, frames: 1, steps: quality ? 30 : 4, guidance: modelID == "sdxl" ? 7 : 1, seed: 734, referenceID: UUID())
        let first = Task { await client.generate(request, reference: reference) }
        try await wait("submit with lost response", seconds: 60) { submittedButReplyLost }
        phone.disconnect(); _ = await first.value
        try await wait("host disconnected") { !host.connected && !host.hasActiveTransport }
        adapter = Stud0GenService(root: serviceRoot, helper: helper, library: library, grants: grants)
        connect()
        try await wait("trusted reconnect") { phone.connected && host.connected }
        await client.refresh()
        try await wait("reconnect refresh completes") { !client.working && client.authorized }
        await client.resume()
        try check(client.job?.id == request.id && !phone.requiresApproval, "Lost submit response + host adapter restart resumes same UUID")
        let uploaded = serviceRoot.appendingPathComponent("references/\(SavedMac.fingerprint(identity))/\(request.referenceID!.uuidString).png")
        try check(try Data(contentsOf: uploaded) == reference, "Encrypted reference upload preserves bytes")
        var changed = request; changed.prompt = "Changed"
        let conflict = await adapter.handle(.init(operation: "submit", body: try JSONEncoder().encode(changed)), identity: identity, name: "Test")
        try check(conflict.error != nil, "Same UUID with changed payload rejected")
        try grants.set([.jobs], for: Data(repeating: 9, count: 32))
        let stranger = await adapter.handle(.init(operation: "status", body: try JSONEncoder().encode(ReachJobID(request.id))), identity: Data(repeating: 9, count: 32), name: "Other")
        try check(stranger.error != nil, "Other device cannot inspect owned job")
        let cancelled = ReachGenerationRequest(modelID: modelID, prompt: "Cancellation test", width: 256, height: 256, frames: 1, steps: 4, guidance: 1)
        let queued = await adapter.handle(.init(operation: "submit", body: try JSONEncoder().encode(cancelled)), identity: identity, name: "Test")
        try check(queued.error == nil, "Second job queued by authoritative app")
        let cancellation = await adapter.handle(.init(operation: "cancel", body: try JSONEncoder().encode(ReachJobID(cancelled.id))), identity: identity, name: "Test")
        try check(cancellation.error == nil, "Owned job cancellation reaches native app")
        var cancelledState: ReachRemoteJob?
        for _ in 0..<20 {
            let response = await adapter.handle(.init(operation: "status", body: try JSONEncoder().encode(ReachJobID(cancelled.id))), identity: identity, name: "Test")
            cancelledState = try? JSONDecoder().decode(ReachRemoteJob.self, from: response.body)
            if cancelledState?.state == "Cancelled" { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        try check(cancelledState?.state == "Cancelled", "Native app confirms terminal cancellation")
        let deadline = Date().addingTimeInterval(live ? 600 : 10)
        while client.job?.isTerminal != true, Date() < deadline {
            try await Task.sleep(for: .seconds(2)); await client.poll()
            print("PROGRESS: \(client.job?.state ?? "unknown") \(client.job?.detail ?? client.message)")
        }
        try check(client.job?.hasResult == true, "Mac generation completed")
        if !live {
            let transfer = Task { await client.download() }
            try await wait("interrupted download") { downloadReplyLost }
            phone.disconnect(); _ = await transfer.value
            try await wait("disconnect during download") { !host.connected && !host.hasActiveTransport }
            connect()
            try await wait("download reconnect") { phone.connected && host.connected }
            await client.refresh()
            try await wait("download reconnect refresh completes") { !client.working && client.authorized }
        }
        await client.download()
        guard let result = client.result else { throw Failure(description: client.message) }
        try check(FileManager.default.fileExists(atPath: result.path), "Encrypted result download and SHA-256 verification")
        if !live { try check(downloadCalls >= 3, "Interrupted multi-chunk download resumes from local offset") }
        if !live { try check(try String(contentsOf: library.appendingPathComponent("submissions")) == "2", "Retry created no duplicate job") }
        let list = await adapter.handle(.init(operation: "jobs"), identity: identity, name: "Test")
        let summaries = try JSONDecoder().decode([ReachRemoteJobSummary].self, from: list.body)
        try check(Set(summaries.map(\.id)) == Set([request.id, cancelled.id]), "Mac returns only owned tracked jobs")
        let inventory = await adapter.handle(.init(operation: "references"), identity: identity, name: "Test")
        let staged = try JSONDecoder().decode([ReachReferenceInfo].self, from: inventory.body)
        try check(staged.count == 1 && staged[0].complete && !staged[0].inUse, "Completed reference quota inventory")
        let deletion = await adapter.handle(.init(operation: "deleteReference", body: try JSONEncoder().encode(ReachJobID(request.referenceID!))), identity: identity, name: "Test")
        try check(deletion.error == nil && !FileManager.default.fileExists(atPath: uploaded.path), "Delete staged reference without deleting completed native result")
        await client.resume()
        try check(client.job?.id == request.id && client.job?.hasResult == true, "Completed job resumes after staged reference deletion")
        let badOffset = await adapter.handle(.init(operation: "download", body: try JSONEncoder().encode(ReachDownloadRequest(id: request.id, offset: -1))), identity: identity, name: "Test")
        try check(badOffset.error != nil, "Negative download offset rejected")
        let invalid = ReachUploadChunk(id: UUID(), offset: 0, total: 1, sha256: String(repeating: "0", count: 64), data: Data([0]))
        let badReference = await adapter.handle(.init(operation: "upload", body: try JSONEncoder().encode(invalid)), identity: identity, name: "Test")
        try check(badReference.error != nil, "Corrupt reference rejected before submission")
        phone.send(.input(.init(kind: "text", text: "should never reach desktop")))
        try await Task.sleep(for: .milliseconds(100))
        try check(phone.connected && host.connected, "Service-only client cannot send desktop input")
        try adapter.revokeAll()
        let revoked = await adapter.handle(.init(operation: "download", body: try JSONEncoder().encode(ReachDownloadRequest(id: request.id, offset: 0))), identity: identity, name: "Test")
        try check(revoked.error != nil, "Revocation blocks result access immediately")
        phone.disconnect(); try await wait("disconnect before scope escalation test") { !host.connected && !host.hasActiveTransport }
        var escalationRejected = false
        phone.onConnectionFailure = { _ in escalationRejected = true }
        phone.serviceOnly = false
        connect()
        try await wait("service identity desktop escalation rejected") { escalationRejected && !host.connected }
        try check(!host.connected, "Service pairing cannot upgrade to desktop on reconnect")
        print("ARTIFACTS: \(root.path)")
        print("RESULT: \(result.path)")
        print("JOB: \(request.id.uuidString)")
    }
}
