import Foundation

enum ShopProduct: Hashable, Identifiable, Sendable {
  case smallTip, mediumTip, largeTip
  case owen, samir, gabriel, eli
  case halloween, holidays, squeakyClean, knockKnock
  case hostedPack(String)

  static let tips: [Self] = [.smallTip, .mediumTip, .largeTip]
  static let builtIn: [Self] = tips + [.owen, .samir, .gabriel, .eli, .halloween, .holidays, .squeakyClean, .knockKnock]
  private static let prefix = "com.mimikmeapps.dadjokes."
  private static let packPrefix = prefix + "pack."

  var id: String {
    let suffix = switch self {
    case .smallTip: "tip.small"
    case .mediumTip: "tip.medium"
    case .largeTip: "tip.large"
    case .owen: "performer.owen"
    case .samir: "performer.samir"
    case .gabriel: "performer.gabriel"
    case .eli: "performer.eli"
    case .halloween: "pack.halloween"
    case .holidays: "pack.holidays"
    case .squeakyClean: "pack.squeakyclean"
    case .knockKnock: "pack.knockknock"
    case .hostedPack(let slug): "pack.\(slug)"
    }
    return Self.prefix + suffix
  }
  var isTip: Bool { Self.tips.contains(self) }
  var requiresKokoro: Bool {
    switch self {
    case .owen, .samir, .gabriel, .eli: true
    default: false
    }
  }

  init?(id: String) {
    if let product = Self.builtIn.first(where: { $0.id == id }) {
      self = product
    } else {
      guard id.hasPrefix(Self.packPrefix) else { return nil }
      let slug = String(id.dropFirst(Self.packPrefix.count))
      guard HostedJokePack.isSlug(slug) else { return nil }
      self = .hostedPack(slug)
    }
  }

  var title: LocalizedStringResource {
    switch self {
    case .smallTip: "Small Tip"
    case .mediumTip: "Medium Tip"
    case .largeTip: "Large Tip"
    case .owen: "Owen"
    case .samir: "Samir"
    case .gabriel: "Gabriel"
    case .eli: "Eli"
    case .halloween: "Halloween"
    case .holidays: "Holidays"
    case .squeakyClean: "Squeaky Clean"
    case .knockKnock: "Knock Knock"
    case .hostedPack: "Joke Pack"
    }
  }
}
