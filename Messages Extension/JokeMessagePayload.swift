import Foundation

enum JokeMessagePayload {
  private static let prefix = "data:application/json;base64,"
  private static let maximumLength = 5_000

  static func makeURL(for joke: Joke) -> URL? {
    guard let data = try? SharedJokeFile(joke: joke).attachmentData() else { return nil }
    let encoded = prefix + data.base64EncodedString()
    guard encoded.utf8.count <= maximumLength else { return nil }
    return URL(string: encoded)
  }

  static func read(_ url: URL) -> Joke? {
    let encoded = url.absoluteString
    guard encoded.utf8.count <= maximumLength else { return nil }
    if !encoded.hasPrefix(prefix) { return readLegacyCard(url) }
    guard let data = Data(base64Encoded: String(encoded.dropFirst(prefix.count))),
          let document = try? JSONDecoder().decode(SharedJokeFile.self, from: data) else { return nil }
    return try? document.joke()
  }

  private static func readLegacyCard(_ url: URL) -> Joke? {
    // Previously sent cards can be decoded by the extension without opening their URL.
    guard url.scheme == "https", url.host == "bradlchr.github.io",
          url.path == "/dad-jokes/message" || url.path == "/dad-jokes/message/",
          url.port == nil, url.user == nil, url.password == nil, url.query == nil,
          let token = url.fragment, let appLink = URL(string: "dadjokes-comedy://shared#\(token)") else { return nil }
    return try? SharedJokeFile.open(appLink)
  }
}
