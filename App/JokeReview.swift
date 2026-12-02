import Foundation
import Observation

@MainActor
@Observable
final class JokeReview {
  static let shared = JokeReview()
  static let writeReview = URL(string: "https://apps.apple.com/app/id1540591828?action=write-review")!

  private let storageKey = "joke-review-progress"
  private let defaults: UserDefaults
  private var progress: Progress

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    if let data = defaults.data(forKey: storageKey),
       let saved = try? JSONDecoder().decode(Progress.self, from: data) {
      progress = saved
    } else {
      progress = Progress()
    }
  }

  var isEligible: Bool {
    switch progress.requests {
    case 0: progress.added >= 5 || progress.shared || progress.performed >= 10
    case 1: progress.openings >= 25
    default: false
    }
  }

  func record(_ event: Event) {
    if progress.requests == 0 {
      switch event {
      case .added: progress.added += 1
      case .shared: progress.shared = true
      case .performed: progress.performed += 1
      case .opened: return
      }
    } else if progress.requests == 1, event == .opened {
      progress.openings += 1
    } else {
      return
    }
    persist()
  }

  func takeRequest() -> Bool {
    guard isEligible else { return false }
    progress.requests += 1
    progress.openings = 0
    persist()
    return true
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(progress) { defaults.set(data, forKey: storageKey) }
  }

  enum Event { case added, shared, performed, opened }

  private struct Progress: Codable {
    var added = 0
    var shared = false
    var performed = 0
    var openings = 0
    var requests = 0
  }
}
