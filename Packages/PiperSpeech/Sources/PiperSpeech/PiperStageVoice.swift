public enum PiperStageVoice: String, CaseIterable, Sendable {
  case martin = "Martin"
  case ravi = "Ravi"
  case mateo = "Mateo"
  case kenji = "Kenji"
  case owen = "Owen"
  case samir = "Samir"
  case gabriel = "Gabriel"
  case eli = "Eli"
  case audience = "Audience"

  public static let providerVoices: [Self] = [.martin, .ravi, .mateo, .kenji]

  public var identifier: String {
    "com.mimikmeapps.dadjokes.piper.\(rawValue.lowercased())"
  }

  // Indices in the bundled LibriTTS-R model’s speaker map.
  var speaker: Int32 {
    switch self {
    case .martin: 805
    case .ravi: 5
    case .mateo: 615
    case .kenji: 84
    case .owen: 32
    case .samir: 477
    case .gabriel: 53
    case .eli: 596
    case .audience: 245
    }
  }

  var speed: Float {
    switch self {
    case .martin: 0.91
    case .ravi: 0.97
    case .mateo: 1.01
    case .kenji: 0.94
    case .owen: 0.88
    case .samir: 1.03
    case .gabriel: 1.06
    case .eli: 0.96
    case .audience: 1.07
    }
  }
  // A beat between clauses marked by a dash or an ellipsis.
  public var clausePause: Double {
    switch self {
    case .martin: 0.25
    case .ravi: 0.19
    case .mateo: 0.13
    case .kenji: 0.23
    case .owen: 0.28
    case .samir: 0.16
    case .gabriel: 0.17
    case .eli: 0.22
    case .audience: 0.13
    }
  }
}
