// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LinkEaseSSH",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LinkEaseSSH", targets: ["LinkEaseSSH"])
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", from: "1.14.0")
    ],
    targets: [
        .executableTarget(
            name: "LinkEaseSSH",
            dependencies: ["SwiftTerm"]
        ),
        .testTarget(name: "LinkEaseSSHTests", dependencies: ["LinkEaseSSH"])
    ]
)
