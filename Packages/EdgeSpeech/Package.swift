// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "EdgeSpeech",
  platforms: [.iOS("26.0"), .macOS("26.0")],
  products: [.library(name: "EdgeSpeech", targets: ["EdgeSpeech"])],
  dependencies: [
    .package(url: "https://github.com/google-ai-edge/mediapipe.git",
             revision: "1b9800ed7baddd397b888eaaaf0c841fe0358241")
  ],
  targets: [
    .target(name: "EdgeSpeech", dependencies: [
      .product(name: "MediaPipeTasksAudio", package: "mediapipe", condition: .when(platforms: [.iOS]))
    ])
  ]
)
