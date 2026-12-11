// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TapSpend",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "ExpenseCore", targets: ["ExpenseCore"]),
    ],
    dependencies: [
        // Test-only. Pinned exactly (requirement 21.6).
        .package(url: "https://github.com/x-sheep/swift-property-based.git", exact: "2.1.0"),
    ],
    targets: [
        // Cross-platform business logic. Foundation only (requirements 18.1, 16.5).
        .target(name: "ExpenseCore"),
        .testTarget(
            name: "ExpenseCoreTests",
            dependencies: [
                "ExpenseCore",
                .product(name: "PropertyBased", package: "swift-property-based"),
            ]
        ),

        // Development-only tooling. Never linked into the iOS app.
        .target(name: "DevEnvironmentCore"),
        .executableTarget(
            name: "dev-environment",
            dependencies: ["DevEnvironmentCore"],
            path: "Tools/dev-environment"
        ),
        .testTarget(
            name: "DevEnvironmentCoreTests",
            dependencies: [
                "DevEnvironmentCore",
                .product(name: "PropertyBased", package: "swift-property-based"),
            ]
        ),
    ]
)
