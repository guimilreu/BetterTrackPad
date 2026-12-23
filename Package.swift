// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BetterTrackPad",
    defaultLocalization: "pt-BR",
    platforms: [.macOS(.v14)],
    targets: [
        // O que não depende do macOS: medidas, montagem, gestos e animação. É aqui que ficam as regras.
        .target(name: "TrackpadCore", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .target(name: "CMultitouch"),
        .executableTarget(
            name: "BetterTrackPad",
            dependencies: ["TrackpadCore", "CMultitouch"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "TrackpadCoreTests", dependencies: ["TrackpadCore"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "BetterTrackPadTests", dependencies: ["BetterTrackPad"], swiftSettings: [.defaultIsolation(MainActor.self)])
    ]
)
