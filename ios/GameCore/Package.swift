// swift-tools-version:5.9
// Logic thuần của game (không phụ thuộc giao diện): bản đồ, địa hình, sau này kinh tế, lính, Vua, trận.
// Port dần từ bản TypeScript ở nhánh Live (src/game, src/map).
import PackageDescription

let package = Package(
    name: "GameCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GameCore", targets: ["GameCore"])],
    targets: [
        .target(name: "GameCore", resources: [.copy("Resources/local-maps.json"), .copy("Resources/europe-grid.json"), .copy("Resources/world-grid.json")]),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore"]),
    ]
)
