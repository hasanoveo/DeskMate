// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DeskMateKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "Core", targets: ["Core"]),
        .library(name: "Storage", targets: ["Storage"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "Export", targets: ["Export"]),
        .library(name: "AI", targets: ["AI"]),
        .library(name: "Agent", targets: ["Agent"]),
        .library(name: "MCP", targets: ["MCP"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.0"),
    ],
    targets: [
        // Models, settings and app logic. No UI.
        .target(name: "Core", resources: [.process("Resources")]),
        // Local database and migrations.
        .target(name: "Storage", dependencies: ["Core", .product(name: "GRDB", package: "GRDB.swift")]),
        // Design tokens and base UI components.
        .target(name: "DesignSystem"),
        // Documents that leave the app: the PDF of a task. No app UI.
        .target(name: "Export", dependencies: ["Core"]),
        // AI providers and what the app asks of them. No UI, no other module.
        .target(name: "AI"),
        // The agent: its tools over the user's tasks and notes, its instructions and the conversation.
        // No UI, no database: data comes through `AgentDataSource`.
        .target(name: "Agent", dependencies: ["AI", "Core"]),
        // The Model Context Protocol (plan 025): the agent's tools offered to an MCP client such as
        // Claude. No UI, no transport: the app hands it one message at a time.
        .target(name: "MCP", dependencies: ["Agent"]),

        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "StorageTests", dependencies: ["Storage"]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),
        .testTarget(name: "ExportTests", dependencies: ["Export"]),
        .testTarget(name: "AITests", dependencies: ["AI"]),
        .testTarget(name: "AgentTests", dependencies: ["Agent"]),
        .testTarget(name: "MCPTests", dependencies: ["MCP"]),
    ]
)
