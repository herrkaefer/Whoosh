// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Whoosh", platforms: [.macOS(.v13)],
  products: [.executable(name: "Whoosh", targets: ["Whoosh"])],
  dependencies: [.package(url: "https://github.com/herrkaefer/SwiftEdgeTTS.git", exact: "1.4.0")],
  targets: [
    .target(
      name: "WhooshCore", dependencies: [.product(name: "SwiftEdgeTTS", package: "SwiftEdgeTTS")]),
    .executableTarget(
      name: "Whoosh",
      dependencies: ["WhooshCore", .product(name: "SwiftEdgeTTS", package: "SwiftEdgeTTS")]),
    .testTarget(name: "WhooshCoreTests", dependencies: ["WhooshCore"]),
    .testTarget(
      name: "WhooshPlaybackTests", dependencies: ["Whoosh"], resources: [.copy("Fixtures")]),
  ])
