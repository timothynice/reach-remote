import Foundation
import Darwin

extension ServiceTests {
    @MainActor static func crashWorker(_ args: [String]) async throws {
        let point = args[2], root = URL(fileURLWithPath: args[3]), namespace = args[4]
        let grants = ReachServiceGrants(namespace: namespace)
        let adapter = Stud0GenService(root: root.appendingPathComponent("host"), helper: URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Tests/ServiceTests/helper.py"), library: root.appendingPathComponent("library"), grants: grants)
        adapter.fault = { if $0 == point { _exit(86) } }
        let payload = try Data(contentsOf: root.appendingPathComponent("request.json"))
        _ = await adapter.handle(.init(operation: "submit", body: payload), identity: Data(repeating: 4, count: 32), name: "Crash fixture")
        throw Failure(description: "Crash boundary was not reached: \(point)")
    }
    @MainActor static func crashRecovery() async throws {
        let namespace = "reach.crash.tests." + UUID().uuidString
        let grants = ReachServiceGrants(namespace: namespace)
        let identity = Data(repeating: 4, count: 32)
        try grants.set(Set(ReachServiceScope.allCases), for: identity)
        defer { try? ReachIdentityStore(namespace: namespace).deleteAll() }
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/crash-tests/\(UUID().uuidString)")
        for point in ["beforeReceipt", "afterReceipt", "afterRequest", "beforeSubmit", "afterSubmit", "beforeReply"] {
            let root = base.appendingPathComponent(point)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let request = ReachGenerationRequest(modelID: "flux2-klein", prompt: "Crash recovery fixture")
            let payload = try JSONEncoder().encode(request)
            try payload.write(to: root.appendingPathComponent("request.json"))
            let child = Process(); child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            child.arguments = ["--crash-worker", point, root.path, namespace]
            child.standardOutput = FileHandle.nullDevice; child.standardError = FileHandle.nullDevice
            try child.run()
            // No inference runs in the child. Keep the actor available to run helpers.
            while child.isRunning { try await Task.sleep(for: .milliseconds(30)) }
            try check(child.terminationStatus == 86, "Real process death at \(point)")
            let adapter = Stud0GenService(root: root.appendingPathComponent("host"), helper: URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Tests/ServiceTests/helper.py"), library: root.appendingPathComponent("library"), grants: grants)
            let response = await adapter.handle(.init(operation: "submit", body: payload), identity: identity, name: "Recovered fixture")
            try check(response.error == nil, "Recover durable submission after \(point)")
            let job = try JSONDecoder().decode(ReachRemoteJob.self, from: response.body)
            let count = try String(contentsOf: root.appendingPathComponent("library/submissions"))
            try check(job.id == request.id && count == "1", "Exactly one backend job after \(point)")
        }
    }
}
