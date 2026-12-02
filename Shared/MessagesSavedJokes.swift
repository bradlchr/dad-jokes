#if os(iOS)
import CryptoKit
import Foundation

enum MessagesSavedJokes {
  private static var directory: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: MessagesJokeLibrary.appGroup)?
      .appending(path: "SavedJokesFromMessages", directoryHint: .isDirectory)
  }

  struct Entry {
    var file: URL
    var joke: Joke
  }

  static func fingerprint(for joke: Joke) -> String {
    let text = joke.normalizedText.precomposedStringWithCanonicalMapping
    return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  static func contains(_ joke: Joke) -> Bool {
    guard let directory else { return false }
    let file = directory.appending(path: fingerprint(for: joke) + ".json")
    return FileManager.default.fileExists(atPath: file.path)
  }

  static func enqueue(_ joke: Joke) throws {
    guard let directory else { throw CocoaError(.fileWriteNoPermission) }
    if contains(joke) || MessagesJokeLibrary.load().hasCopy(of: joke) { return }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var saved = joke
    saved.source = .shared
    saved.dateAdded = .now
    let file = directory.appending(path: fingerprint(for: joke) + ".json")
    try JSONEncoder().encode(saved).write(to: file, options: [.atomic])
  }

  static func pending() -> [Entry] {
    guard let directory,
          let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                                   options: .skipsHiddenFiles) else { return [] }
    return files.compactMap { file in
      guard file.pathExtension == "json",
            let data = try? Data(contentsOf: file),
            let joke = try? JSONDecoder().decode(Joke.self, from: data),
            joke.source == .shared, fingerprint(for: joke) + ".json" == file.lastPathComponent else { return nil }
      return Entry(file: file, joke: joke)
    }
  }

  static func acknowledge(_ entry: Entry) {
    try? FileManager.default.removeItem(at: entry.file)
  }
}
#endif
