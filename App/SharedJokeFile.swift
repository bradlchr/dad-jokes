import Foundation
import UniformTypeIdentifiers

extension UTType {
  static let dadJoke = UTType(exportedAs: "com.mimikmeapps.dadjokes.joke", conformingTo: .json)
}

struct SharedJokeFile: Codable, Sendable {
  private static let maximumBytes = 256 * 1024
  private static let maximumLinkBytes = 12_000
  private static let shareScheme = "dadjokes-comedy"

  var version = 1
  var setup: String
  var punchline: String
  var isMature: Bool
  var knockKnockCaller: String?

  init(joke: Joke) {
    setup = joke.displaySetup
    punchline = joke.punchline
    isMature = joke.isMature
    knockKnockCaller = joke.knockKnock?.caller
  }

  func makeTemporaryFile() throws -> URL {
    let data = try attachmentData()
    let directory = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "Dad Joke.dadjoke")
    try data.write(to: url, options: .atomic)
    return url
  }

  func attachmentData() throws -> Data {
    let data = try JSONEncoder().encode(self)
    guard data.count <= Self.maximumBytes else { throw CocoaError(.fileWriteOutOfSpace) }
    return data
  }

  var appLink: URL? {
    guard let data = try? attachmentData(), data.count <= Self.maximumLinkBytes else { return nil }
    let token = data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    return URL(string: "\(Self.shareScheme)://shared#\(token)")
  }

  static func canOpen(_ url: URL) -> Bool {
    if url.isFileURL {
      return url.pathExtension.caseInsensitiveCompare("dadjoke") == .orderedSame ||
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType) == .dadJoke
    }
    return url.scheme == shareScheme && url.host == "shared" && url.path.isEmpty
  }

  static func open(_ url: URL) throws -> Joke {
    if url.isFileURL { return try read(url).joke() }
    guard canOpen(url), let token = url.fragment, token.utf8.count <= 16_000,
          token.wholeMatch(of: #/[A-Za-z0-9_-]+/#) != nil, token.count % 4 != 1 else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let padded = token.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") +
      String(repeating: "=", count: (4 - token.count % 4) % 4)
    guard let data = Data(base64Encoded: padded), data.count <= maximumLinkBytes else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return try JSONDecoder().decode(Self.self, from: data).joke()
  }

  static func read(_ url: URL) throws -> Self {
    guard url.startAccessingSecurityScopedResource() else { return try decodeFile(url) }
    defer { url.stopAccessingSecurityScopedResource() }

    var coordinationError: NSError?
    var result: Result<Self, Error>?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { fileURL in
      result = Result { try decodeFile(fileURL) }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw CocoaError(.fileReadUnknown) }
    return try result.get()
  }

  private static func decodeFile(_ url: URL) throws -> Self {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard let data = try handle.read(upToCount: maximumBytes + 1),
          data.count <= maximumBytes else { throw CocoaError(.fileReadCorruptFile) }
    return try JSONDecoder().decode(Self.self, from: data)
  }

  func joke() throws -> Joke {
    let setup = self.setup.trimmingCharacters(in: .whitespacesAndNewlines)
    let punchline = self.punchline.trimmingCharacters(in: .whitespacesAndNewlines)
    guard version == 1, !setup.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    if let caller = knockKnockCaller {
      let name = caller.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty, !punchline.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
      return Joke(setup: name, punchline: punchline, isMature: isMature, kind: .knockKnock, source: .shared)
    }
    return Joke(setup: setup, punchline: punchline, isMature: isMature, source: .shared)
  }
}
