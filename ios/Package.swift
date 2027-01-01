// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FieldOpsCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "FieldOpsCore", targets: ["FieldOpsCore"])],
    targets: [
        .target(name: "FieldOpsCore", path: "Core", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "FieldOpsCoreTests", dependencies: ["FieldOpsCore"], path: "CoreTests")
    ]
)
