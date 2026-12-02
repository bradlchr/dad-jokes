import Foundation

struct Joke: Codable, Equatable, Identifiable, Sendable {
  var id: String = UUID().uuidString
  var setup: String
  var punchline = ""
  var categories: [String] = []
  var isMature = false
  var dateAdded: Date?
  var narration: JokeNarration?
  var artwork: Data?
  var kind: JokeKind?
  var source: JokeSource?

  var knockKnock: KnockKnock? {
    kind == .knockKnock ? KnockKnock(caller: setup, punchline: punchline) : nil
  }

  var displaySetup: String {
    knockKnock?.turns.dropLast().map(\.text).joined(separator: "\n") ?? setup
  }

  var text: String {
    punchline.isEmpty ? displaySetup : "\(displaySetup)\n\(punchline)"
  }

  var hasPunchline: Bool { !punchline.isEmpty }

  static func split(_ text: String) -> (setup: String, punchline: String) {
    guard let question = text.indices.reversed().first(where: { index in
      let next = text.index(after: index)
      return text[index] == "?" && next < text.endIndex && text[next].isWhitespace
    }) else { return (text, "") }
    let punchline = text[text.index(after: question)...].trimmingCharacters(in: .whitespacesAndNewlines)
    return punchline.isEmpty ? (text, "") : (String(text[...question]), punchline)
  }

  var normalizedText: String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
  }
}

enum JokeSource: String, Codable, Sendable {
  case shared
}

enum JokeKind: String, Codable, Hashable, Sendable {
  case standard, knockKnock
}

struct KnockKnock: Sendable {
  var caller: String
  var punchline: String

  struct Turn: Equatable, Sendable {
    var speaker: Speaker
    var text: String
  }

  enum Speaker: Sendable {
    case dad, audience
  }

  var turns: [Turn] {
    let name = caller.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.init(charactersIn: ".!?")))
    return [
      Turn(speaker: .dad, text: String(localized: "Knock, knock!")),
      Turn(speaker: .audience, text: String(localized: "Who’s there?")),
      Turn(speaker: .dad, text: name),
      Turn(speaker: .audience, text: String(localized: "\(name) who?")),
      Turn(speaker: .dad, text: punchline)
    ]
  }
}

struct JokeNarration: Codable, Equatable, Sendable {
  var setup: String
  var punchline: String
}
