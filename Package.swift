// swift-tools-version:6.1
import PackageDescription

let package = Package(
    name: "Encotch",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "Encotch",
            path: "Sources/Encotch",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
