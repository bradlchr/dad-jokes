import Foundation

enum MessagesStageSettings {
  private static let castKey = "messages-stage-available-performers"
  private static var defaults: UserDefaults? {
    UserDefaults(suiteName: MessagesJokeLibrary.appGroup)
  }

  static func publishFavorite(_ preference: String) {
    defaults?.set(preference, forKey: StagePerformer.preferenceKey)
  }

  static func publishCast(_ performers: [StagePerformer]) {
    defaults?.set(performers.map(\.rawValue), forKey: castKey)
  }

  static func performer() -> StagePerformer {
    let defaults = self.defaults
    let favorite = defaults?.string(forKey: StagePerformer.preferenceKey) ?? StagePerformer.randomPreference
    let ownedCast = Set(defaults?.stringArray(forKey: castKey) ?? [])
    let available = StagePerformer.allCases.filter {
      StagePerformer.headliners.contains($0) || ownedCast.contains($0.rawValue)
    }
    return StagePerformer.select(preference: favorite, from: available)
  }
}
