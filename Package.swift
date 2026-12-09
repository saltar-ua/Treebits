// swift-tools-version:5.7
// Збирання: `swift build -c release` (бінарники в .build/release) або `./install.sh` (універсальний Treebits.app і хук).
import PackageDescription

let package = Package(
    name: "Treebits",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Treebits", path: "Sources/Treebits"),
        .executableTarget(name: "TreebitsHook", path: "Sources/TreebitsHook"),
    ]
)
