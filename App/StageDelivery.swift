import Foundation

enum StageDelivery {
  case setup, punchline, oneLiner, knockCue, audience, sample

  var pace: Float {
    switch self {
    case .setup: 1.06
    case .punchline: 1
    case .oneLiner, .sample: 1.04
    case .knockCue: 1.03
    case .audience: 1.05
    }
  }

  var pitch: Float {
    switch self {
    case .setup: 40
    case .punchline: 12
    case .oneLiner, .sample: 32
    case .knockCue: 37
    case .audience: 24
    }
  }

  static func spokenText(_ input: String, languageTag: String) -> String {
    let text = input.replacing(
      #/[ \t]+[-‐‑][ \t]+|[‒–—]|-{2,}|\.{3,}|…/#,
      with: "…"
    )
    guard Locale(identifier: languageTag).language.languageCode?.identifier == "en" else { return text }

    // These spoken forms preserve the sounds of wordplay in the built-in catalog.
    let pronunciations = [
      ("omega-3", "omega three"),
      ("oak-y", "oak ee"),
      ("hill-arious", "hill areas"),
      ("anti-buy-yacht-ics (antibiotics)", "anti buy yacht ics"),
      ("naan disclosure", "non disclosure"),
      ("it’d be cheep", "it’d be cheap"),
      ("I.C.U.", "I see you.")
    ]
    let pronounced = pronunciations.reduce(text) { result, pair in
      result.replacingOccurrences(of: pair.0, with: pair.1, options: .caseInsensitive)
    }
    return pronounced.replacingOccurrences(
      of: #"(?<=[\p{L}\p{N}])[-‐‑](?=[\p{L}\p{N}])"#,
      with: " ", options: .regularExpression
    )
  }
}
