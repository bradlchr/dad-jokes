import Foundation

struct MessagesJokeLibrary: Codable, Sendable {
  static let appGroup = "group.dadjokes.core.data"
  static let maturityPreference = "include-mature-jokes"
  var jokes: [Joke]
  var favorites: Set<String> = []
  var includesMature: Bool?
  var hiddenJokeFingerprints: Set<String>?

  private static var location: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appending(path: "MessagesLibrary.json")
  }

  static func load() -> Self {
    let data = location.flatMap { try? Data(contentsOf: $0) }
    var snapshot = data.flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
      ?? Self(jokes: JokeCatalog.jokes.filter { !$0.isMature })
    #if os(iOS)
    let pending = MessagesSavedJokes.pending().map(\.joke).filter { snapshot.includesMature == true || !$0.isMature }
    if !pending.isEmpty {
      let existing = Set(snapshot.jokes.map(\.normalizedText))
      snapshot.jokes.insert(contentsOf: pending.filter { !existing.contains($0.normalizedText) }, at: 0)
    }
    #endif
    return snapshot
  }

  #if os(iOS)
  func hasCopy(of joke: Joke) -> Bool {
    let text = joke.normalizedText
    return jokes.contains { $0.id == joke.id || $0.normalizedText == text } ||
      hiddenJokeFingerprints?.contains(MessagesSavedJokes.fingerprint(for: joke)) == true
  }
  #endif

  static func publish(jokes: [Joke], favorites: Set<String>, includeMature: Bool) throws {
    guard let location else { return }
    let entries = jokes.filter { includeMature || !$0.isMature }.map { joke in
      Joke(id: joke.id, setup: joke.setup, punchline: joke.punchline,
           categories: joke.categories, isMature: joke.isMature, kind: joke.kind)
    }
    #if os(iOS)
    let hidden = includeMature ? nil : Set(jokes.lazy.filter(\.isMature).map(MessagesSavedJokes.fingerprint(for:)))
    #else
    let hidden: Set<String>? = nil
    #endif
    let snapshot = Self(jokes: entries, favorites: favorites.intersection(entries.map(\.id)),
                        includesMature: includeMature, hiddenJokeFingerprints: hidden)
    try JSONEncoder().encode(snapshot).write(to: location, options: .atomic)
  }
}
