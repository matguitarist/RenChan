// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RenChan",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Sparkle updates, the language picker and window behavior, shared by my Mac apps. Brings Sparkle.
        .package(url: "https://github.com/matguitarist/AppShellKit", from: "0.5.0"),
        // The Log page's viewer, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/LogKit", from: "0.8.0"),
        // Covers as small HEIC, thumbnails and their cache, shared by my apps.
        .package(url: "https://github.com/matguitarist/PictureKit", from: "0.5.0"),
        // Runs ditto, tar, zip and the like without blocking or hanging, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/ProcessKit", from: "0.5.0"),
        // Zips with Zip Slip checks, unpacked beside the target and moved in whole, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/ArchiveKit", from: "0.4.0"),
        // Downloads with progress, retries, resume and a SHA-256 check, shared by my apps.
        .package(url: "https://github.com/matguitarist/DownloadKit", from: "0.5.0"),
        // Clones, folder sizes, symlink resolution and a JSON file saved once changes settle, shared by my apps.
        .package(url: "https://github.com/matguitarist/FileKit", from: "0.5.0"),
        // The self-test's and snapshots' plumbing (the /tmp guard, PASS and FAIL lines, captures), shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/AppTestKit", from: "0.4.0"),
        // Steam's store details and pictures, shared by my apps that touch Steam.
        .package(url: "https://github.com/matguitarist/SteamKit", from: "0.4.0"),
    ],
    targets: [
        // Ren'Py detection, runtimes, launching and mods, with no SwiftUI, so tests run without the app.
        .target(name: "RenChanKit", dependencies: [.product(name: "LogKit", package: "LogKit"),
                                                  .product(name: "PictureKit", package: "PictureKit"),
                                                  .product(name: "ProcessKit", package: "ProcessKit"),
                                                  .product(name: "ArchiveKit", package: "ArchiveKit"),
                                                  .product(name: "DownloadKit", package: "DownloadKit"),
                                                  .product(name: "FileKit", package: "FileKit"),
                                                  .product(name: "SteamKit", package: "SteamKit")]),
        .executableTarget(
            name: "RenChan",
            dependencies: ["RenChanKit",
                           .product(name: "AppShellDesign", package: "AppShellKit"),
                           .product(name: "AppShellUpdates", package: "AppShellKit"),
                           .product(name: "LogKitUI", package: "LogKit"),
                           .product(name: "PictureKitUI", package: "PictureKit"),
                           .product(name: "ProcessKit", package: "ProcessKit"),
                           .product(name: "FileKit", package: "FileKit"),
                           .product(name: "AppTestKit", package: "AppTestKit")],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)],
            // Sparkle.framework sits in Contents/Frameworks (build.sh copies it).
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "RenChanKitTests", dependencies: ["RenChanKit", .product(name: "LogKit", package: "LogKit"),
                                                           .product(name: "PictureKit", package: "PictureKit"),
                                                           .product(name: "ProcessKit", package: "ProcessKit"),
                                                           .product(name: "DownloadKit", package: "DownloadKit"),
                                                           .product(name: "FileKit", package: "FileKit")]),
    ]
)
