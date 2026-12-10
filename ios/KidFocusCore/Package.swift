// swift-tools-version:6.0
import PackageDescription

// KidFocusCore: phần lõi thuần Swift (Foundation only, không UIKit/SwiftUI) được port
// từ app Android (com.kidfocus.timer.domain). Package này build và test được bằng
// Command Line Tools: `swift build` / `swift test` (Swift Testing, không cần XCTest).
let package = Package(
    name: "KidFocusCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "KidFocusCore", targets: ["KidFocusCore"]),
    ],
    targets: [
        .target(
            name: "KidFocusCore",
            path: "Sources/KidFocusCore"
        ),
        .testTarget(
            name: "KidFocusCoreTests",
            dependencies: ["KidFocusCore"],
            path: "Tests/KidFocusCoreTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
