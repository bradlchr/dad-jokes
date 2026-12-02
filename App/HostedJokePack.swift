import Foundation

struct HostedJokePack: Decodable, Hashable, Sendable {
  var slug: String
  var name: String
  var description: String
  var category: String
  var jokeCount: Int
  var revision: Int
  var previews: [Line]
  var isListed: Bool?

  var product: ShopProduct { .hostedPack(slug) }
  var fileName: String { "\(slug)-\(revision).json" }

  var isValid: Bool {
    Self.isSlug(slug) && (1...999_999).contains(revision) &&
      Self.hasText(name, limit: 60) && Self.hasText(description, limit: 500) &&
      Self.hasText(category, limit: 60) && (3...5).contains(previews.count) &&
      (previews.count...500).contains(jokeCount) && Self.hasValidLines(previews)
  }

  func makeJoke(_ line: Line) -> Joke {
    Joke(id: "pack-hosted-\(slug)/\(line.id)", setup: line.setup, punchline: line.punchline ?? "",
         categories: [category], kind: line.kind)
  }

  func decodeJokes(from data: Data) throws -> [Joke] {
    let lines = try JSONDecoder().decode([Line].self, from: data)
    guard lines.count == jokeCount, Self.hasValidLines(lines), Set(previews).isSubset(of: Set(lines)) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return lines.map(makeJoke)
  }

  static func isSlug(_ value: String) -> Bool {
    value.wholeMatch(of: #/[a-z0-9]+(?:-[a-z0-9]+)*/#) != nil && value.utf8.count <= 40
  }

  private static func hasText(_ value: String, limit: Int) -> Bool {
    !value.isEmpty && value.count <= limit && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func hasValidLines(_ lines: [Line]) -> Bool {
    Set(lines.map(\.id)).count == lines.count && lines.allSatisfy { line in
      isSlug(line.id) && hasText(line.setup, limit: 2_000) &&
        (line.punchline.map { hasText($0, limit: 2_000) } ?? true) &&
        (line.kind != .knockKnock || line.punchline != nil)
    }
  }

  struct Line: Decodable, Hashable, Sendable {
    var id: String
    var setup: String
    var punchline: String?
    var kind: JokeKind?
  }
}
