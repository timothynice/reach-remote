import Foundation

@main struct DiagnosticsFileTests {
    @MainActor static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("reach-diagnostic-test-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: root) }
        let log = root.appendingPathComponent("Reach/Diagnostics.log")
        ReachDiagnostics.appendDiagnosticLine("first\n", to: log)
        precondition((try? String(contentsOf: log, encoding: .utf8)) == "first\n")
        let directoryMode = try files.attributesOfItem(atPath: log.deletingLastPathComponent().path)[.posixPermissions] as! NSNumber
        let fileMode = try files.attributesOfItem(atPath: log.path)[.posixPermissions] as! NSNumber
        precondition(directoryMode.intValue == 0o700 && fileMode.intValue == 0o600, "Diagnostics must be private to the owner")
        ReachDiagnostics.appendDiagnosticLine("second\n", to: log)
        precondition((try? String(contentsOf: log, encoding: .utf8)) == "first\nsecond\n", "Appending must preserve earlier events")

        let victim = root.appendingPathComponent("unrelated.txt")
        try Data("unrelated content".utf8).write(to: victim)
        let linkedLog = root.appendingPathComponent("Linked/Diagnostics.log")
        try files.createDirectory(at: linkedLog.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.createSymbolicLink(at: linkedLog, withDestinationURL: victim)
        ReachDiagnostics.appendDiagnosticLine("must not append", to: linkedLog)
        precondition((try? String(contentsOf: victim, encoding: .utf8)) == "unrelated content", "A log symlink must not redirect writes")

        let hardLink = root.appendingPathComponent("HardLinked/Diagnostics.log")
        try files.createDirectory(at: hardLink.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.linkItem(at: victim, to: hardLink)
        ReachDiagnostics.appendDiagnosticLine("must not append", to: hardLink)
        precondition((try? String(contentsOf: victim, encoding: .utf8)) == "unrelated content", "Hard-linked files must not be modified")

        let realDirectory = root.appendingPathComponent("OtherDirectory", isDirectory: true)
        try files.createDirectory(at: realDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let directoryLink = root.appendingPathComponent("LinkedDirectory", isDirectory: true)
        try files.createSymbolicLink(at: directoryLink, withDestinationURL: realDirectory)
        ReachDiagnostics.appendDiagnosticLine("must not append", to: directoryLink.appendingPathComponent("Diagnostics.log"))
        precondition(!files.fileExists(atPath: realDirectory.appendingPathComponent("Diagnostics.log").path), "A directory symlink must be rejected")
        let originalMode = try files.attributesOfItem(atPath: realDirectory.path)[.posixPermissions] as! NSNumber
        precondition(originalMode.intValue == 0o755, "Rejected directory targets must keep their permissions")

        try Data(repeating: 65, count: 256 * 1024 + 1).write(to: log)
        ReachDiagnostics.appendDiagnosticLine("after rotation\n", to: log)
        precondition((try? String(contentsOf: log, encoding: .utf8)) == "after rotation\n", "Rotation must preserve the current event")
        print("PASS: private diagnostic permissions, append, symlink/hard-link rejection, directory-link rejection and bounded rotation")
    }
}
