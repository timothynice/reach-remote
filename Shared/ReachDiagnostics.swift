import Foundation
import OSLog
import Darwin

/// Local lifecycle metadata only. Never pass identities, names, room secrets, codes,
/// screen content, clipboard data, input events, or network URLs to this logger.
@MainActor public enum ReachDiagnostics {
    private static let logger = Logger(subsystem: "com.timothynice.reach", category: "connection")
    public static var logURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Reach", isDirectory: true)
            .appendingPathComponent("Diagnostics.log")
    }
    public static func record(component: String, event: String, metadata: String = "") {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(component) \(event) \(metadata)\n"
        logger.notice("\(line, privacy: .public)")
        appendDiagnosticLine(line, to: logURL)
    }

    static func appendDiagnosticLine(_ line: String, to url: URL) {
        let directory = url.deletingLastPathComponent()
        let files = FileManager.default
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                      attributes: [.posixPermissions: 0o700])
            let attributes = try files.attributesOfItem(atPath: directory.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory,
                  (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid() else { return }
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        } catch { return }

        // Reject symlink redirection; nonblocking open also avoids waiting on a precreated FIFO.
        let descriptor = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, mode_t(0o600))
        guard descriptor >= 0 else { return }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var status = stat()
        guard fstat(descriptor, &status) == 0,
              status.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              status.st_uid == getuid(), status.st_nlink == 1, fchmod(descriptor, mode_t(0o600)) == 0 else { return }
        if status.st_size > 256 * 1024 {
            // Rotate the verified file descriptor, preserving the current event.
            guard ftruncate(descriptor, 0) == 0 else { return }
        }
        guard let data = line.data(using: .utf8) else { return }
        try? handle.write(contentsOf: data)
    }
    static func errorCode(_ error: Error) -> String {
        let value = error as NSError
        // Domains and numeric codes contain no payload or endpoint values.
        return "domain=\(value.domain) code=\(value.code)"
    }
}
