import Foundation

enum JokePack: Hashable, Identifiable {
  case halloween, holidays, squeakyClean, knockKnock
  case hosted(HostedJokePack)

  static let bundled: [Self] = [.halloween, .holidays, .squeakyClean, .knockKnock]

  var id: String { product.id }

  var title: String {
    if case .hosted(let pack) = self { return pack.name }
    return String(localized: product.title)
  }

  var product: ShopProduct {
    switch self {
    case .halloween: .halloween
    case .holidays: .holidays
    case .squeakyClean: .squeakyClean
    case .knockKnock: .knockKnock
    case .hosted(let pack): pack.product
    }
  }

  var blurb: String {
    switch self {
    case .halloween: String(localized: "Ghosts, pumpkins, and a few scares that end in groans.")
    case .holidays: String(localized: "Thanksgiving table jokes, Christmas groaners, and puns for the New Year’s countdown.")
    case .squeakyClean: String(localized: "Gentle wordplay for family dinners, classrooms, and the back seat.")
    case .knockKnock: String(localized: "Take turns with the crowd in these door-to-door jokes.")
    case .hosted(let pack): pack.description
    }
  }

  var artwork: String {
    switch self {
    case .halloween: "CategoryPresetPumpkin"
    case .holidays: "CategoryHoliday"
    case .squeakyClean: "CategoryPresetSunflower"
    case .knockKnock: "CategoryKnockKnock"
    case .hosted: "CategoryPuns"
    }
  }

  var previewJokes: [Joke] {
    if case .hosted(let pack) = self { return pack.previews.map(pack.makeJoke) }
    return Array(bundledJokes.prefix(4))
  }

  var jokeCount: Int {
    if case .hosted(let pack) = self { return pack.jokeCount }
    return bundledJokes.count
  }

  var bundledJokes: [Joke] {
    switch self {
    case .halloween: Self.catalog["halloween"] ?? []
    case .holidays: Self.catalog["holidays"] ?? []
    case .squeakyClean: Self.catalog["squeakyClean"] ?? []
    case .knockKnock: Self.catalog["knockKnock"] ?? []
    case .hosted: []
    }
  }

  private static let catalog: [String: [Joke]] = {
    guard let url = Bundle.main.url(forResource: "JokePacks", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let decoded = try? JSONDecoder().decode([String: [Joke]].self, from: data) else { return [:] }
    return decoded
  }()
}
