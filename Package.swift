// swift-tools-version:5.7
// Збирання: `swift build -c release` (бінарники в .build/release) або `./install.sh` (універсальний Treebits.app і хук).
import PackageDescription

let package = Package(
    name: "Treebits",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Treebits", path: "Sources/Treebits"),
        .executableTarget(name: "TreebitsHook", path: "Sources/TreebitsHook"),
        // `swift test`: розбір транскриптів Claude Code на фікстурах (потрібен Xcode, не лише Command Line Tools)
        .testTarget(name: "TreebitsTests", dependencies: ["Treebits"], path: "Tests/TreebitsTests"),
        .testTarget(name: "TreebitsHookTests", dependencies: ["TreebitsHook"], path: "Tests/TreebitsHookTests"),
    ]
)
