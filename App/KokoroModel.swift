#if os(iOS) && arch(arm64)
import CryptoKit
import Foundation

@MainActor
enum KokoroModel {
  private static let artifact = URL(string: "https://huggingface.co/litert-community/Kokoro-82M/resolve/bf1c2405642aa310bd210205c22d3ae1abc253fb/kokoro_int8_gpu_fp16.litertlm")!
  private static let digest = "1ef178b127ec48c737daf17eabb4cea5f6b3ffbc510aced270fe5c267bbeac52"
  private static let privateDirectory = URL.applicationSupportDirectory
    .appending(path: "DadJokesVoices", directoryHint: .isDirectory)
  private static var sharedDirectory: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: MessagesJokeLibrary.appGroup)?
      .appending(path: "DadJokesVoices", directoryHint: .isDirectory)
  }

  static var isInstalled: Bool { installedModel != nil }

  private static var installedModel: URL? {
    sharedDirectory.flatMap(model(in:)) ?? model(in: privateDirectory)
  }

  private static func model(in directory: URL) -> URL? {
    [artifact.lastPathComponent, "Kokoro-82M.litertlm"]
      .map { directory.appending(path: $0) }
      .first { FileManager.default.fileExists(atPath: $0.path) }
  }

  static func shareInstalledModel() {
    guard let sharedDirectory, model(in: sharedDirectory) == nil,
          let installed = model(in: privateDirectory) else { return }
    do {
      try prepare(sharedDirectory)
      try FileManager.default.moveItem(at: installed, to: sharedDirectory.appending(path: artifact.lastPathComponent))
    } catch {
      // The original remains available to the app if the shared container cannot be written.
    }
  }

  static func playbackLocation() throws -> URL {
    guard let installedModel else { throw CocoaError(.fileNoSuchFile) }
    return installedModel
  }

  static func download() async throws {
    guard !isInstalled else { return }
    let (incoming, response) = try await URLSession.shared.download(from: artifact)
    defer { try? FileManager.default.removeItem(at: incoming) }
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    let validator = Task.detached(priority: .utility) { try checksum(for: incoming) }
    let actual = try await withTaskCancellationHandler {
      try await validator.value
    } onCancel: {
      validator.cancel()
    }
    try Task.checkCancellation()
    guard actual == digest else { throw CocoaError(.fileReadCorruptFile) }
    guard !isInstalled else { return }
    let directory = sharedDirectory ?? privateDirectory
    try prepare(directory)
    try FileManager.default.moveItem(at: incoming, to: directory.appending(path: artifact.lastPathComponent))
  }

  private static func prepare(_ destination: URL) throws {
    var directory = destination
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? directory.setResourceValues(values)
  }

  nonisolated private static func checksum(for url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hasher = SHA256()
    while let bytes = try handle.read(upToCount: 1024 * 1024), !bytes.isEmpty {
      try Task.checkCancellation()
      hasher.update(data: bytes)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
#endif
