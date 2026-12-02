import Foundation

struct JokePerformance: Identifiable {
  var id = UUID()
  var joke: Joke
  var performer: StagePerformer
  var pose: StagePose
  var autoplay: Bool

  @MainActor
  init(joke: Joke, performer: StagePerformer, autoplay: Bool = false) {
    self.joke = joke
    self.performer = performer
    self.pose = StagePose.next(for: performer)
    self.autoplay = autoplay
  }
}

enum StagePlayback {
  case manual, autoplay
}

extension StagePerformer {
  static let encoreCast = allCases.filter { $0.product != nil }

  var product: ShopProduct? {
    switch self {
    case .owen: .owen
    case .samir: .samir
    case .gabriel: .gabriel
    case .eli: .eli
    default: nil
    }
  }
}
