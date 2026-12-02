import Foundation
import Observation
import OSLog

@Observable
@MainActor
final class JokeLibrary {
  let narrationOptimizer = JokeNarrationOptimizer()
  private(set) var archive = JokeLibrary.loadArchive()
  private(set) var migration = Migration.checking
  private static let manualOrderKey = "library-manual-order"
  private(set) var manualOrder = UserDefaults.standard.stringArray(forKey: manualOrderKey) ?? []
  private var deck: [String] = []
  private var deckAllowsMature = false
  private var recoveredCount = JokeLibrary.loadSavedLibrary()?.recoveredCount
  @ObservationIgnored private var knockKnockMigrationTask: Task<Void, Never>?
  @ObservationIgnored private var checkedKnockKnockIDs =
    Set(UserDefaults.standard.stringArray(forKey: knockKnockMigrationKey) ?? [])
  private static let knockKnockMigrationKey = "knock-knock-migration-checked-ids"
  private static let migrationLogger = Logger(subsystem: "com.mimikmeapps.dadjokes", category: "LibraryMigration")

  nonisolated static let storageKey = "joke-library-v1"
  private nonisolated static var libraryFile: URL {
    URL.applicationSupportDirectory.appending(path: "DadJokesLibrary/Library.json")
  }

  private var isRecovering = false
  var migrationMessage: String {
    switch migration {
    case .checking: String(localized: "Checking for your original library…")
    case .recovered(let count): String(localized: "Your original library is ready in Library. \(count) jokes were recovered.")
    case .unavailable: String(localized: "You can check for an original library again or import a backup in Settings.")
    case .failed: String(localized: "Your original library couldn’t be read right now. You can try again in Settings.")
    }
  }

  var canRetryRecovery: Bool {
    switch migration {
    case .unavailable, .failed: true
    case .checking, .recovered: false
    }
  }

  var jokes: [Joke] { archive.jokes }
  private static var defaultCategories: [JokeCategory] {
    JokeCatalog.categories.filter { $0.name != "Favorites" }
  }

  var categories: [JokeCategory] {
    let custom = Set(jokes.flatMap(\.categories)).union(archive.categoryNames)
    let defaults = Self.defaultCategories.map { archive.renamedDefaultCategories?[$0.name] ?? $0.name }
    let names = custom.union(defaults).subtracting(archive.removedCategories ?? []).subtracting(["Favorites"])
    let originals = originalCategoryNames
    return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
      .map { name in
        let original = originals[name] ?? name
        return JokeCategory(name: name, image: Self.defaultCategories.first { $0.name == original }?.image ?? "tag")
      }
  }

  var originalCategoryNames: [String: String] {
    Dictionary((archive.renamedDefaultCategories ?? [:]).map { ($0.value, $0.key) },
               uniquingKeysWith: { first, _ in first })
  }

  func reservedCategoryNames(editing originalName: String? = nil) -> [String] {
    let originalDefault = originalName.map { originalCategoryNames[$0] ?? $0 }
    return categories.map(\.name).filter { $0 != originalName }
      + Self.defaultCategories.map(\.name).filter { name in
        name != originalDefault && (originalName != nil || archive.renamedDefaultCategories?[name] != nil)
      }
  }

  func saveCategory(name: String, icon: Data?, replacing previousName: String? = nil) {
    guard !name.isEmpty, name.caseInsensitiveCompare("Favorites") != .orderedSame,
          !reservedCategoryNames(editing: previousName).contains(where: {
            $0.caseInsensitiveCompare(name) == .orderedSame
          }),
          previousName.map({ previous in categories.contains { $0.name == previous } }) ?? true
    else { return }

    var updated = archive
    if let previousName, previousName != name {
      if let original = originalCategoryNames[previousName] ??
        Self.defaultCategories.first(where: { $0.name == previousName })?.name {
        var renamed = updated.renamedDefaultCategories ?? [:]
        renamed[original] = original == name ? nil : name
        updated.renamedDefaultCategories = renamed
      }
      updated.categoryNames.remove(previousName)
      updated.categoryIcons?[previousName] = nil
      updated.removedCategories = (updated.removedCategories ?? []).union([previousName])
      for index in updated.jokes.indices {
        updated.jokes[index].categories = updated.jokes[index].categories.map { $0 == previousName ? name : $0 }
      }
    }
    updated.categoryNames.insert(name)
    updated.removedCategories?.remove(name)
    var icons = updated.categoryIcons ?? [:]
    icons[name] = icon
    updated.categoryIcons = icons
    archive = updated
    saveArchive()
  }

  func deleteCategory(named name: String) {
    var updated = archive
    updated.categoryNames.remove(name)
    updated.categoryIcons?[name] = nil
    updated.removedCategories = (updated.removedCategories ?? []).union([name])
    for index in updated.jokes.indices {
      updated.jokes[index].categories.removeAll { $0 == name }
    }
    archive = updated
    saveArchive()
  }

  func resetCategories() {
    let defaults = Set(Self.defaultCategories.map(\.name))
    let originalNames = originalCategoryNames
    var updated = archive
    for index in updated.jokes.indices {
      updated.jokes[index].categories = updated.jokes[index].categories
        .map { originalNames[$0] ?? $0 }.filter { defaults.contains($0) }
    }
    updated.categoryNames = defaults
    updated.categoryIcons = nil
    updated.renamedDefaultCategories = nil
    updated.removedCategories = nil
    archive = updated
    saveArchive()
  }

  func contains(_ joke: Joke) -> Bool { jokes.contains { $0.id == joke.id } }
  func hasCopy(of joke: Joke) -> Bool {
    let text = joke.normalizedText
    return jokes.contains { $0.id == joke.id || $0.normalizedText == text }
  }

  @discardableResult
  func addIfNew(_ joke: Joke) -> Bool {
    guard !hasCopy(of: joke) else { return false }
    return save(joke)
  }

  func isFavorite(_ joke: Joke) -> Bool { archive.favorites.contains(joke.id) }
  func hasGroaned(_ joke: Joke) -> Bool { archive.groans.contains(joke.id) }

  func saveManualOrder(_ visibleOrder: [String]) {
    let currentIDs = jokes.map(\.id)
    let currentSet = Set(currentIDs)
    let saved = manualOrder.filter { currentSet.contains($0) }
    let savedSet = Set(saved)
    let fullOrder = saved + currentIDs.filter { !savedSet.contains($0) }
    let visible = Set(visibleOrder)
    guard visible.count == visibleOrder.count, visible.isSubset(of: currentSet) else { return }

    var replacements = visibleOrder.makeIterator()
    manualOrder = fullOrder.map { visible.contains($0) ? replacements.next() ?? $0 : $0 }
    UserDefaults.standard.set(manualOrder, forKey: Self.manualOrderKey)
  }

  @discardableResult
  func save(_ joke: Joke, isFavorite: Bool? = nil, categoryDrafts: [String: Data?] = [:]) -> Bool {
    var updatedArchive = archive
    let draftNames = Set(joke.categories).intersection(categoryDrafts.keys)
    let allowedDrafts = draftNames.subtracting(archive.renamedDefaultCategories?.keys.map { $0 } ?? [])
    updatedArchive.removedCategories?.subtract(allowedDrafts)
    var updated = Self.applyingCategoryChanges(to: joke, in: updatedArchive)
    let previous = jokes.first { $0.id == joke.id }
    let textChanged = previous?.setup != joke.setup || previous?.punchline != joke.punchline || previous?.kind != joke.kind
    updated.dateAdded = previous == nil ? joke.dateAdded ?? .now : previous?.dateAdded
    updated.source = previous?.source ?? joke.source
    updated.narration = textChanged ? nil : previous?.narration
    if let index = updatedArchive.jokes.firstIndex(where: { $0.id == joke.id }) {
      updatedArchive.jokes[index] = updated
    } else {
      updatedArchive.jokes.insert(updated, at: 0)
    }
    if let isFavorite {
      if isFavorite {
        updatedArchive.favorites.insert(joke.id)
      } else {
        updatedArchive.favorites.remove(joke.id)
      }
    }
    let names = Set(updated.categories)
    let newIcons = categoryDrafts.compactMapValues { $0 }.filter { names.contains($0.key) }
    if !newIcons.isEmpty {
      updatedArchive.categoryIcons = (updatedArchive.categoryIcons ?? [:]).merging(newIcons) { existing, _ in existing }
    }
    updatedArchive.categoryNames.formUnion(names)
    do {
      try Self.writeLibrary(SavedLibrary(archive: updatedArchive, recoveredCount: recoveredCount))
    } catch {
      return false
    }
    archive = updatedArchive
    if previous == nil { JokeReview.shared.record(.added) }
    if textChanged { narrationOptimizer.schedule(updated, in: self) }
    return true
  }

  func applyNarration(_ narration: JokeNarration, to original: Joke) {
    guard let index = archive.jokes.firstIndex(where: { $0.id == original.id }),
          archive.jokes[index].setup == original.setup,
          archive.jokes[index].punchline == original.punchline,
          archive.jokes[index].knockKnock == nil,
          archive.jokes[index].narration != narration else { return }
    archive.jokes[index].narration = narration
    saveArchive()
  }

  func currentVersion(of joke: Joke) -> Joke {
    jokes.first { $0.id == joke.id } ?? Self.applyingCategoryChanges(to: joke, in: archive)
  }

  func delete(_ joke: Joke) {
    archive.jokes.removeAll { $0.id == joke.id }
    archive.favorites.remove(joke.id)
    archive.groans.remove(joke.id)
    saveArchive()
  }

  func toggleFavorite(_ joke: Joke) {
    if !archive.favorites.insert(joke.id).inserted {
      archive.favorites.remove(joke.id)
    } else if !contains(joke) {
      var added = Self.applyingCategoryChanges(to: joke, in: archive)
      added.dateAdded = joke.dateAdded ?? .now
      archive.jokes.insert(added, at: 0)
    }
    saveArchive()
  }

  func toggleGroan(_ joke: Joke) {
    if !archive.groans.insert(joke.id).inserted { archive.groans.remove(joke.id) }
    saveArchive()
  }

  func next(excluding currentID: String, allowsMature: Bool) -> Joke? {
    let candidates = jokes.filter { allowsMature || !$0.isMature }
    if deck.isEmpty || deckAllowsMature != allowsMature {
      deck = candidates.map(\.id).shuffled()
      deckAllowsMature = allowsMature
      if deck.first == currentID, deck.count > 1 {
        deck.swapAt(0, 1)
      }
    }
    while !deck.isEmpty {
      let id = deck.removeFirst()
      if id != currentID, let joke = candidates.first(where: { $0.id == id }) {
        return joke
      }
    }
    return candidates.filter { $0.id != currentID }.randomElement()
  }

  @discardableResult
  func merge(_ incoming: JokeArchive) -> Int {
    let (merged, count) = Self.merging(incoming, into: archive)
    archive = merged
    saveArchive()
    migrateKnockKnockJokes()
    return count
  }

  func addPurchasedJokes(_ pack: JokePack, jokes: [Joke]) throws -> Int {
    var current = archive
    var incoming = jokes
    var knockKnockCategory: String?
    if pack == .knockKnock, !incoming.isEmpty {
      let name = knockKnockDestination(in: &current)
      knockKnockCategory = name
      for index in incoming.indices { incoming[index].categories = [name] }
    }
    let existingIDs = Set(current.jokes.map(\.id))
    let newJokes = incoming.filter { !existingIDs.contains($0.id) }
    var (updated, count) = Self.merging(JokeArchive(jokes: newJokes), into: current)
    if let knockKnockCategory {
      let packIDs = Set(incoming.map(\.id))
      let packText = Set(incoming.map(\.normalizedText))
      for index in updated.jokes.indices
      where packIDs.contains(updated.jokes[index].id) || packText.contains(updated.jokes[index].normalizedText) {
        updated.jokes[index].categories.removeAll { $0 == KnockKnockMigration.formerPackCategory }
        if !updated.jokes[index].categories.contains(knockKnockCategory) {
          updated.jokes[index].categories.append(knockKnockCategory)
        }
      }
    } else if count == 0 {
      return 0
    }
    try Self.writeLibrary(SavedLibrary(archive: updated, recoveredCount: recoveredCount))
    archive = updated
    deck.removeAll()
    return count
  }

  func recoverOriginalLibrary() async {
    guard !isRecovering else { return }
    defer {
      #if os(iOS)
      importJokesSavedInMessages()
      #endif
      migrateKnockKnockJokes()
    }
    if let previous = recoveredCount {
      migration = .recovered(previous)
      return
    }
    isRecovering = true
    migration = .checking
    defer { isRecovering = false }
    do {
      let local = try await Task.detached(priority: .userInitiated) {
        try LegacyLibraryMigration.localArchive()
      }.value
      try Task.checkCancellation()
      let recovered: JokeArchive?
      if let local {
        recovered = local
      } else {
        let cloud = try await LegacyLibraryMigration.cloudArchive()
        recovered = cloud.flatMap { $0.jokes.isEmpty && $0.categoryNames.isEmpty ? nil : $0 }
      }
      try Task.checkCancellation()
      guard let recovered else {
        migration = .unavailable
        return
      }
      let result = if Self.loadSavedLibrary() == nil && UserDefaults.standard.data(forKey: Self.storageKey) == nil {
        recovered
      } else {
        Self.merging(recovered, into: archive, preserveCategories: true).0
      }
      try Self.writeLibrary(SavedLibrary(archive: result, recoveredCount: recovered.jokes.count))
      archive = result
      recoveredCount = recovered.jokes.count
      deck.removeAll()
      migration = .recovered(recovered.jokes.count)
    } catch is CancellationError {
      migration = .failed
    } catch {
      migration = .failed
    }
  }

  func migrateKnockKnockJokes() {
    if case .checking = migration { return }
    guard knockKnockMigrationTask == nil else { return }
    let categoryAliases = Set(categories.map(\.name).filter(isKnockKnockCategory))
    let packIDs = Set(JokePack.knockKnock.bundledJokes.map(\.id))
    let needsPackRepair = archive.jokes.contains {
      packIDs.contains($0.id) && $0.categories.contains(KnockKnockMigration.formerPackCategory)
    }
    let candidates = archive.jokes.filter { joke in
      joke.knockKnock == nil && joke.categories.contains(where: categoryAliases.contains)
    }
    guard needsPackRepair || !candidates.isEmpty else { return }
    knockKnockMigrationTask = Task(priority: .utility) { [weak self] in
      guard let self else { return }
      defer { knockKnockMigrationTask = nil }
      if needsPackRepair { repairPurchasedKnockKnockCategories(packIDs: packIDs) }
      var pending: [Joke] = []
      var conversions: [(Joke, KnockKnock)] = []
      for joke in candidates {
        if let dialogue = KnockKnockMigration.parse(joke.text) {
          conversions.append((joke, dialogue))
        } else if !checkedKnockKnockIDs.contains(joke.id) {
          pending.append(joke)
        }
      }
      applyKnockKnockConversions(conversions)
      for joke in pending where JokeSpeech.isAvailable {
        do {
          let dialogue = try await JokeSpeech.prepareKnockKnock(joke.text)
          if let dialogue, !applyKnockKnockConversions([(joke, dialogue)]) { continue }
          checkedKnockKnockIDs.insert(joke.id)
          UserDefaults.standard.set(Array(checkedKnockKnockIDs), forKey: Self.knockKnockMigrationKey)
        } catch {
          Self.migrationLogger.debug("Apple Intelligence could not check a knock-knock joke: \(error.localizedDescription, privacy: .private)")
        }
      }
    }
  }

  private func isKnockKnockCategory(_ name: String) -> Bool {
    KnockKnockMigration.matchesCategory(name) ||
      originalCategoryNames[name].map(KnockKnockMigration.matchesCategory) == true
  }

  @discardableResult
  private func applyKnockKnockConversions(_ conversions: [(Joke, KnockKnock)]) -> Bool {
    guard !conversions.isEmpty else { return false }
    var updated = archive
    for (original, dialogue) in conversions {
      guard let index = updated.jokes.firstIndex(where: { $0.id == original.id }),
            updated.jokes[index].kind == original.kind,
            updated.jokes[index].setup == original.setup,
            updated.jokes[index].punchline == original.punchline,
            updated.jokes[index].categories.contains(where: isKnockKnockCategory) else { continue }
      updated.jokes[index].kind = .knockKnock
      updated.jokes[index].setup = dialogue.caller
      updated.jokes[index].punchline = dialogue.punchline
      updated.jokes[index].narration = nil
    }
    return saveMigratedArchive(updated)
  }

  private func repairPurchasedKnockKnockCategories(packIDs: Set<String>) {
    var updated = archive
    let name = knockKnockDestination(in: &updated)
    let former = KnockKnockMigration.formerPackCategory
    for index in updated.jokes.indices
    where packIDs.contains(updated.jokes[index].id) && updated.jokes[index].categories.contains(former) {
      updated.jokes[index].categories.removeAll { $0 == former }
      if !updated.jokes[index].categories.contains(name) { updated.jokes[index].categories.append(name) }
    }
    saveMigratedArchive(updated)
  }

  private func knockKnockDestination(in archive: inout JokeArchive) -> String {
    let name = KnockKnockMigration.categoryName
    if let existing = categories.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
      return existing.name
    }
    archive.categoryNames.insert(name)
    archive.removedCategories?.remove(name)
    return name
  }

  @discardableResult
  private func saveMigratedArchive(_ updated: JokeArchive) -> Bool {
    guard updated.jokes != archive.jokes else { return false }
    do {
      try Self.writeLibrary(SavedLibrary(archive: updated, recoveredCount: recoveredCount))
      archive = updated
      return true
    } catch {
      Self.migrationLogger.error("Could not save the knock-knock migration: \(error.localizedDescription, privacy: .private)")
      return false
    }
  }

  private static func merging(_ incoming: JokeArchive, into current: JokeArchive,
                              preserveCategories: Bool = false) -> (JokeArchive, Int) {
    var result = current
    var existingByText = Dictionary(current.jokes.enumerated().map { ($0.element.normalizedText, $0.offset) },
                                    uniquingKeysWith: { current, _ in current })
    var usedIDs = Set(current.jokes.map(\.id))
    var inserted: [Joke] = []
    let originalCount = current.jokes.count
    for var joke in incoming.jokes where !joke.setup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      joke = applyingCategoryChanges(to: joke, in: current)
      let oldID = joke.id
      if let index = existingByText[joke.normalizedText] {
        let existingID: String
        if index < originalCount {
          existingID = result.jokes[index].id
          result.jokes[index].source = result.jokes[index].source ?? joke.source
          if preserveCategories {
            let categories = result.jokes[index].categories
            result.jokes[index].categories = Array(Set(categories).union(joke.categories)).sorted()
            result.jokes[index].dateAdded = result.jokes[index].dateAdded ?? joke.dateAdded
          }
          // Keep distinct legacy entries with identical wording.
          if preserveCategories { existingByText.removeValue(forKey: joke.normalizedText) }
        } else {
          let insertedIndex = index - originalCount
          existingID = inserted[insertedIndex].id
          inserted[insertedIndex].source = inserted[insertedIndex].source ?? joke.source
        }
        if incoming.favorites.contains(oldID) { result.favorites.insert(existingID) }
        if incoming.groans.contains(oldID) { result.groans.insert(existingID) }
        continue
      }
      if usedIDs.contains(joke.id) { joke.id = UUID().uuidString }
      usedIDs.insert(joke.id)
      if !preserveCategories { existingByText[joke.normalizedText] = originalCount + inserted.count }
      if !preserveCategories { joke.dateAdded = joke.dateAdded ?? .now }
      inserted.append(joke)
      if incoming.favorites.contains(oldID) { result.favorites.insert(joke.id) }
      if incoming.groans.contains(oldID) { result.groans.insert(joke.id) }
    }
    result.jokes.insert(contentsOf: inserted, at: 0)
    result.categoryNames.formUnion(incoming.categoryNames)
    if let icons = incoming.categoryIcons, !icons.isEmpty {
      result.categoryIcons = (result.categoryIcons ?? [:]).merging(icons) { existing, _ in existing }
    }
    return (result, inserted.count)
  }

  private static func applyingCategoryChanges(to joke: Joke, in archive: JokeArchive) -> Joke {
    var updated = joke
    var seen: Set<String> = []
    updated.categories = joke.categories
      .map { name in
        archive.categoryNames.contains(name) && archive.removedCategories?.contains(name) != true
          ? name : archive.renamedDefaultCategories?[name] ?? name
      }
      .filter { archive.removedCategories?.contains($0) != true && seen.insert($0).inserted }
    return updated
  }

  nonisolated static func loadArchive() -> JokeArchive {
    if let saved = loadSavedLibrary() { return saved.archive }
    guard let data = UserDefaults.standard.data(forKey: storageKey),
          let archive = try? JSONDecoder().decode(JokeArchive.self, from: data) else {
      return JokeArchive(jokes: JokeCatalog.jokes)
    }
    return archive
  }

  @discardableResult
  private func saveArchive() -> Bool {
    do {
      try Self.writeLibrary(SavedLibrary(archive: archive, recoveredCount: recoveredCount))
      return true
    } catch {
      return false
    }
  }

  private nonisolated static func loadSavedLibrary() -> SavedLibrary? {
    guard let data = try? Data(contentsOf: libraryFile) else { return nil }
    return try? JSONDecoder().decode(SavedLibrary.self, from: data)
  }

  private nonisolated static func writeLibrary(_ library: SavedLibrary) throws {
    let data = try JSONEncoder().encode(library)
    try FileManager.default.createDirectory(at: libraryFile.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
    try data.write(to: libraryFile, options: .atomic)
    #if os(iOS)
    publishMessagesLibrary(library.archive)
    #endif
  }

  #if os(iOS)
  func importJokesSavedInMessages() {
    if case .checking = migration { return }
    for entry in MessagesSavedJokes.pending() {
      if hasCopy(of: entry.joke) || addIfNew(entry.joke) {
        MessagesSavedJokes.acknowledge(entry)
      }
    }
  }

  func publishMessagesLibrary() {
    Self.publishMessagesLibrary(archive)
  }

  private nonisolated static func publishMessagesLibrary(_ archive: JokeArchive) {
    do {
      try MessagesJokeLibrary.publish(jokes: archive.jokes, favorites: archive.favorites,
                                     includeMature: UserDefaults.standard.bool(forKey: MessagesJokeLibrary.maturityPreference))
    } catch {
      Logger(subsystem: "com.mimikmeapps.dadjokes", category: "Messages")
        .error("Could not publish the library for Messages: \(error.localizedDescription, privacy: .private)")
    }
  }
  #endif

  enum Migration {
    case checking, recovered(Int), unavailable, failed
  }

  private struct SavedLibrary: Codable {
    var archive: JokeArchive
    var recoveredCount: Int?
  }
}
