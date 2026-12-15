// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "Traverse", platforms: [.macOS(.v14), .iOS(.v17)],
  targets: [
    .target(name: "TraverseCore", path: "Core", linkerSettings: [.linkedLibrary("sqlite3")]),
    .testTarget(
      name: "TraverseTests", dependencies: ["TraverseCore"], path: "Tests", exclude: ["Fixture"]),
  ])
