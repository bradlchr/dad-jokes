import Foundation

struct MessagesJokeFilter {
  var query = ""
  var category: String?
  var favoritesOnly = false
  var format: Format = .all

  var hasFilters: Bool { category != nil || favoritesOnly || format != .all }

  func matches(_ library: MessagesJokeLibrary) -> [Joke] {
    let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return library.jokes.filter { joke in
      (!favoritesOnly || library.favorites.contains(joke.id)) &&
      (category.map { joke.categories.contains($0) } ?? true) &&
      format.matches(joke) &&
      (search.isEmpty || joke.text.localizedStandardContains(search) ||
        joke.categories.contains { $0.localizedStandardContains(search) })
    }
  }

  enum Format: CaseIterable, Hashable {
    case all, oneLiner, setupAndPunchline, knockKnock

    var title: LocalizedStringResource {
      switch self {
      case .all: "All Types"
      case .oneLiner: "One-Liners"
      case .setupAndPunchline: "Setup & Punchline"
      case .knockKnock: "Knock Knock"
      }
    }

    func matches(_ joke: Joke) -> Bool {
      switch self {
      case .all: true
      case .oneLiner: !joke.hasPunchline
      case .setupAndPunchline: joke.hasPunchline && joke.kind != .knockKnock
      case .knockKnock: joke.kind == .knockKnock
      }
    }
  }
}
