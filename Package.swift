// swift-tools-version: 6.0
// Só para `swift test` (Tools/testes.sh). O app é compilado pelo build.sh, não por aqui.
import PackageDescription

let package = Package(
    name: "FileDiet",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "FileDiet", path: "Sources"),
        .testTarget(name: "FileDietTests", dependencies: ["FileDiet"], path: "Tests"),
    ]
)
