import Foundation

enum StagePerformer: String, CaseIterable, Identifiable {
  case martin = "Martin"
  case ravi = "Ravi"
  case mateo = "Mateo"
  case kenji = "Kenji"
  case owen = "Owen"
  case samir = "Samir"
  case gabriel = "Gabriel"
  case eli = "Eli"

  static let preferenceKey = "stage-favorite-performer"
  static let randomPreference = "random"
  static let headliners: [Self] = [.martin, .ravi, .mateo, .kenji]

  static func select(preference: String, from available: [Self], excluding last: Self? = nil) -> Self {
    if let favorite = Self(rawValue: preference), available.contains(favorite) { return favorite }
    return available.filter { $0 != last }.randomElement() ?? .martin
  }

  var id: Self { self }
  var image: String { "Stage\(rawValue)" }
  var voiceIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }

  var punchlineBeat: Duration {
    switch self {
    case .martin: .milliseconds(470)
    case .ravi: .milliseconds(320)
    case .mateo: .milliseconds(190)
    case .kenji: .milliseconds(560)
    case .owen: .milliseconds(530)
    case .samir: .milliseconds(280)
    case .gabriel: .milliseconds(325)
    case .eli: .milliseconds(390)
    }
  }

  func deliveryStyle(for delivery: StageDelivery) -> (pace: Float, pitch: Float) {
    let landsPunchline = delivery == .punchline || delivery == .oneLiner
    return switch self {
    case .martin: landsPunchline ? (0.94, -44) : (0.95, -20)
    case .ravi: landsPunchline ? (1.00, 56) : (0.99, 38)
    case .mateo: landsPunchline ? (1.07, 95) : (1.05, 72)
    case .kenji: landsPunchline ? (0.91, -73) : (0.97, -6)
    case .owen: (landsPunchline ? 0.90 : 1, 0)
    case .samir: (landsPunchline ? 1.02 : 1, 0)
    case .gabriel: (landsPunchline ? 1.04 : 1, 66)
    case .eli: (landsPunchline ? 0.97 : 1, -15)
    }
  }

  var introduction: LocalizedStringResource {
    switch self {
    case .martin: "A retired school librarian who keeps a notebook full of jokes his grandkids pretend they haven’t heard."
    case .ravi: "The dad who volunteers to run the neighborhood potluck. He brings a big pot of dal and likes to keep everyone guessing until the last word."
    case .mateo: "A soccer dad who announces backyard games like they’re the World Cup. His kids say his best jokes come from the sidelines."
    case .kenji: "A weekend woodworker who specializes in tiny birdhouses and very quiet punchlines. He likes to let the audience catch up."
    case .owen: "A hardware-store regular whose kids come along for the free popcorn. He somehow comes home with three new jokes and no screws."
    case .samir: "A dad who DJs family parties and knows exactly when to cut the music for a punchline. He keeps a joke ready while the next song queues."
    case .gabriel: "A gay dad who turns school pickup and date night with his husband into quick, playful stories."
    case .eli: "A Filipino American dad and weekend birdwatcher who wears a below-knee prosthesis. His jokes usually land with a dry grin."
    }
  }

  var audition: (setup: LocalizedStringResource, punchline: LocalizedStringResource?) {
    switch self {
    case .martin:
      ("A kid asked if the library had any books about procrastination.",
       "I said, check back tomorrow.")
    case .ravi:
      ("My neighbor asked for the recipe for the bread I brought to the potluck.",
       "First, I made him sign a naan disclosure agreement.")
    case .mateo:
      ("My kid asked why I brought string to the soccer game.",
       "In case the score was tied!")
    case .kenji:
      ("I put my birdhouse up for rent. My daughter asked how much.",
       "I told her it’d be cheep.")
    case .owen:
      ("My kid said it was time to put the drill away. I said, fair enough. I was getting a bit carried away.", nil)
    case .samir:
      ("My kid asked why I took a ladder to the DJ booth. I was playing the top hits.", nil)
    case .gabriel:
      ("My husband and I started a band called Nine Hundred Ninety-Nine Megabytes. We still haven’t gotten a gig.", nil)
    case .eli:
      ("My kid asked if I’d ever seen a bird in pajamas. I said, that sounds like a night owl.", nil)
    }
  }

  var accessibilityDescription: String {
    switch self {
    case .martin: String(localized: "Martin, an older dad with glasses and a gray beard")
    case .ravi: String(localized: "Ravi, a dad wearing a navy turban and marigold kurta")
    case .mateo: String(localized: "Mateo, a dad wearing a coral shirt and using a blue wheelchair")
    case .kenji: String(localized: "Kenji, a dad with silver-streaked hair and a plum jacket")
    case .owen: String(localized: "Owen, a ginger-bearded dad wearing a sage overshirt")
    case .samir: String(localized: "Samir, a dad with a mustache and a rust blazer")
    case .gabriel: String(localized: "Gabriel, a dad in a lilac jacket with a rainbow pin")
    case .eli: String(localized: "Eli, a dad in a blue overshirt with a left below-knee prosthesis")
    }
  }
}

enum StagePose: String, CaseIterable {
  case original = ""
  case aside = "Aside"
  case punchline = "Punchline"

  @MainActor private static var lastPoses: [StagePerformer: Self] = [:]

  @MainActor static func next(for performer: StagePerformer) -> Self {
    let next = allCases.filter { $0 != lastPoses[performer] }.randomElement() ?? .original
    lastPoses[performer] = next
    return next
  }
}
