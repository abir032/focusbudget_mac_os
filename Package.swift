// swift-tools-version: 6.0
import PackageDescription

// Focus Budget for macOS. Layout follows docs/design-package/02-architecture/ARCHITECTURE.md section 13,
// collapsed to three targets so a solo developer can build it with `swift build`:
//   FBCore   pure engines (tracker maths, classifier, accountant, budget, coach, plan, rewards, entitlements)
//   FBStore  SQLite persistence (system sqlite3, no third-party code)
//   FocusBudget  the app: platform adapters, SwiftUI views, menu bar, nudge panels
let package = Package(
    name: "FocusBudget",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "FocusBudget", targets: ["FocusBudget"])
    ],
    targets: [
        .target(name: "FBCore"),
        .target(
            name: "FBStore",
            dependencies: ["FBCore"],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "FocusBudget",
            dependencies: ["FBCore", "FBStore"],
            resources: [.copy("Resources/Scenes"), .copy("Resources/Fonts")]
        ),
        .testTarget(
            name: "FBCoreTests",
            dependencies: ["FBCore", "FBStore"]
        )
    ],
    swiftLanguageModes: [.v5]
)
