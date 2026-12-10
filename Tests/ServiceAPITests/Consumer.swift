import Foundation
import ReachKit

/// Compile-only Stud0Gen handoff example. Own this object for the app's session.
@MainActor final class StandaloneGenerationSession {
    let peer: ReachPeer
    let connection: ReachServiceConnection
    let transfers: ReachServiceTransfers
    init() {
        let peer = ReachPeer(role: .client, name: "Standalone app", storageNamespace: "example.standalone.reach.identity")
        peer.serviceOnly = true
        let connection = ReachServiceConnection(peer: peer)
        self.peer = peer
        self.connection = connection
        self.transfers = ReachServiceTransfers(connection: connection)
        peer.onAuthenticated = { [weak connection] in connection?.authenticated() }
        peer.onDisconnected = { [weak connection] in connection?.disconnected() }
        peer.onMessage = { [weak connection] message in
            if case .serviceResponse(let response) = message { connection?.receive(response) }
        }
    }
    func catalog() async throws -> [ReachRemoteModel] {
        let access = try await connection.access()
        guard access.scopes.contains(.catalog) else { return [] } // Show Mac consent instructions in your UI.
        return try await connection.request("models", ReachServiceAccess(scopes: []), as: [ReachRemoteModel].self)
    }
    func submit(_ persistedRequest: ReachGenerationRequest) async throws -> ReachRemoteJob {
        // Persist the request before calling this. On an uncertain response, query
        // status for this same UUID; never silently create another job ID.
        try await connection.request("submit", persistedRequest, as: ReachRemoteJob.self)
    }
    func status(_ id: UUID) async throws -> ReachRemoteJob {
        try await connection.request("status", ReachJobID(id), as: ReachRemoteJob.self)
    }
    func cancelJob(_ id: UUID) async throws -> ReachRemoteJob {
        try await connection.request("cancel", ReachJobID(id), as: ReachRemoteJob.self)
    }
}
