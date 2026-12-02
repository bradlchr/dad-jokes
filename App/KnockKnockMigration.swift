import Foundation

enum KnockKnockMigration {
  static let categoryName = "Knock Knock"
  static let formerPackCategory = "Knock-Knock"

  static func matchesCategory(_ name: String) -> Bool {
    let normalized = words(in: name).joined(separator: " ")
    return normalized == "knock knock" || normalized == "kock knock"
  }

  private static let dialoguePattern: NSRegularExpression? = {
    let dialogue = #"""
      (?isx)\A\s* ["“‘']* (?: (?: dad | knocker | me ) \s* : \s* )?
      knock [\s\p{P}]+ knock\b [\s\p{P}]*
      (?: (?: audience | responder | you ) \s* : \s* )? ["“‘']*
      who (?: ['’]s | s | \s+is ) \s+there\b [\s\p{P}]*
      (?: (?: dad | knocker | me ) \s* : \s* )? ["“‘']*
      ([^\r\n]{1,90}?) [\s\p{P}]+
      (?: (?: audience | responder | you ) \s* : \s* )? ["“‘']*
      \1 [\s,]+who (?: \s*[?!]+\s* | [\t ]*\R\s* ) [”"’']* \s*
      (?: (?: dad | knocker | me ) \s* : \s* )?
      (\S.*?)
      \s*\z
      """#
    return try? NSRegularExpression(pattern: dialogue)
  }()

  static func parse(_ text: String) -> KnockKnock? {
    guard let match = dialoguePattern?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
          let caller = Range(match.range(at: 1), in: text),
          let punchline = Range(match.range(at: 2), in: text) else { return nil }
    let answer = KnockKnock(caller: String(text[caller]), punchline: String(text[punchline]))
    return validate(answer, in: text)
  }

  static func validate(_ answer: KnockKnock, in text: String) -> KnockKnock? {
    let callerWords = words(in: answer.caller)
    let punchlineWords = words(in: answer.punchline)
    guard !callerWords.isEmpty, answer.caller.count <= 90,
          !answer.caller.contains(where: \.isNewline), !punchlineWords.isEmpty else { return nil }

    let source = text.replacingOccurrences(
      of: #"(?i)\b(dad|me|knocker|you|audience|responder)\s*:"#,
      with: " ", options: .regularExpression
    )
    let sourceWords = words(in: source)
    guard !zip(punchlineWords, punchlineWords.dropFirst()).contains(where: { $0 == ("knock", "knock") }) else {
      return nil
    }
    // Every word must be accounted for. A migration may supply the missing audience cue.
    let question = callerWords + ["who"]
    guard !punchlineWords.starts(with: question) else { return nil }
    let openings = [["knock", "knock", "whos", "there"], ["knock", "knock", "who", "is", "there"]]
    let hasResponse = openings.contains { sourceWords == $0 + callerWords + question + punchlineWords }
    guard hasResponse || openings.contains(where: { sourceWords == $0 + callerWords + punchlineWords }) else { return nil }
    let punctuation = CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines)
    let ending = answer.punchline.trimmingCharacters(in: punctuation)
    let original = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let range = original.range(of: ending, options: [.caseInsensitive, .backwards]),
          original[range.upperBound...].unicodeScalars.allSatisfy(punctuation.contains) else { return nil }
    if !hasResponse {
      let beforePunchline = original[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      guard let boundary = beforePunchline.last, boundary.isNewline || boundary.isPunctuation,
            !answer.caller.contains(where: { ".!?".contains($0) }) else { return nil }
    }
    let caller = answer.caller.trimmingCharacters(in: punctuation)
    let punchline = String(original[range.lowerBound...])
    return KnockKnock(caller: caller, punchline: punchline)
  }

  private static func words(in text: String) -> [String] {
    text.lowercased().replacingOccurrences(of: "’", with: "'")
      .replacingOccurrences(of: "'", with: "")
      .split { !$0.isLetter && !$0.isNumber }
      .map(String.init)
  }
}
