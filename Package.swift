// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ReachKit", platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "ReachKit", targets: ["ReachKit"])],
    targets: [.target(name: "ReachKit", path: "Shared", exclude: ["ReachSymbols.swift", "ScrollRailDynamics.swift", "DisplayNavigation.swift"],
        sources: ["ReachProtocol.swift", "ReachSecurity.swift", "ReachPeer.swift", "ReachDestinations.swift", "ReachDiagnostics.swift", "DisplayGeometry.swift", "ReachServices.swift", "ReachServiceClient.swift", "ReachServiceConnection.swift", "ReachServiceTransfers.swift"])])
