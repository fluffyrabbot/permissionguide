// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "permissionguide",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PermissionGuide", targets: ["PermissionGuide"]),
    ],
    targets: [
        .target(name: "PermissionGuide"),
        .testTarget(name: "PermissionGuideTests", dependencies: ["PermissionGuide"]),
    ]
)
