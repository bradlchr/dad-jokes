import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class JokeStore {
  private(set) var products: [ShopProduct: Product] = [:]
  private(set) var owned: Set<ShopProduct> = []
  private(set) var pending: Set<ShopProduct> = []
  private(set) var activePurchase: ShopProduct?
  private(set) var isRestoring = false
  private(set) var isLoading = false
  private(set) var hasLoaded = false
  private var hostedPacks: [HostedJokePack]
  private var seenPackIDs: Set<String>
  private let catalog: JokePackCatalog
  private let defaults: UserDefaults
  @ObservationIgnored private var isRefreshingPacks = false
  @ObservationIgnored private var listener: Task<Void, Never>?
  @ObservationIgnored private var entitlementRevision = 0

  private static let seenPacksKey = "seen-encore-packs"

  init(catalog: JokePackCatalog = .live, defaults: UserDefaults = .standard) {
    self.catalog = catalog
    self.defaults = defaults
    hostedPacks = catalog.cachedPacks()
    seenPackIDs = Set(defaults.stringArray(forKey: Self.seenPacksKey) ?? [])
  }

  deinit { listener?.cancel() }

  var availablePacks: [JokePack] {
    let visiblePacks = hostedPacks.filter { pack in
      owned.contains(pack.product) || (pack.isListed != false && products[pack.product] != nil)
    }
    return visiblePacks.map(JokePack.hosted) + JokePack.bundled
  }

  var hasNewPacks: Bool { availablePacks.contains { !seenPackIDs.contains($0.id) } }

  func markPacksSeen() {
    guard hasNewPacks else { return }
    seenPackIDs.formUnion(availablePacks.map(\.id))
    defaults.set(seenPackIDs.sorted(), forKey: Self.seenPacksKey)
  }

  func refreshPacks() async {
    guard !isRefreshingPacks else { return }
    isRefreshingPacks = true
    defer { isRefreshingPacks = false }
    if let latest = try? await catalog.refresh(), !Task.isCancelled {
      hostedPacks = latest
    }
    guard !Task.isCancelled else { return }
    await loadProducts(force: true)
  }

  func purchasedJokes(in pack: JokePack) async throws -> [Joke] {
    guard owned.contains(pack.product) else { throw CocoaError(.fileReadNoPermission) }
    guard case .hosted(let hosted) = pack else { return pack.bundledJokes }
    let jokes = try await catalog.jokes(for: hosted)
    guard owned.contains(pack.product) else { throw CocoaError(.fileReadNoPermission) }
    return jokes
  }

  var availablePerformers: [StagePerformer] {
    StagePerformer.allCases.filter { performer in
      performer.product.map(owned.contains) ?? true
    }
  }

  func start() {
    guard listener == nil else { return }
    listener = Task { [weak self] in
      await self?.refreshEntitlements()
      for await result in Transaction.updates {
        guard let self else { return }
        if case .verified(let transaction) = result { await deliver(transaction) }
      }
    }
  }

  func loadProducts(force: Bool = false) async {
    guard !isLoading, force || !hasLoaded else { return }
    isLoading = true
    defer { isLoading = false }
    while !Task.isCancelled {
      let requested = productIDs
      if let available = try? await Product.products(for: requested), !Task.isCancelled {
        products = Dictionary(uniqueKeysWithValues: available.compactMap { item in
          guard let product = ShopProduct(id: item.id),
                item.type == (product.isTip ? .consumable : .nonConsumable) else { return nil }
          return (product, item)
        })
      }
      guard !Task.isCancelled else { return }
      hasLoaded = true
      if requested == productIDs { return }
    }
  }

  private var productIDs: Set<String> {
    Set(ShopProduct.builtIn.map(\.id) + hostedPacks.filter { $0.isListed != false }.map(\.product.id))
  }

  func purchase(_ product: ShopProduct) async -> PurchaseOutcome {
    guard activePurchase == nil, !isRestoring, let item = products[product],
          !pending.contains(product) else { return .cancelled }
    if !product.isTip && owned.contains(product) { return .purchased }
    if product.requiresKokoro {
      #if os(iOS) && arch(arm64)
      guard KokoroModel.isInstalled else { return .failed("Download Kokoro voices before purchasing this dad.") }
      #else
      return .failed("Purchase this dad on your iPhone or iPad after downloading Kokoro voices.")
      #endif
    }
    activePurchase = product
    defer { activePurchase = nil }
    do {
      switch try await item.purchase() {
      case .success(.verified(let transaction)):
        await deliver(transaction)
        return .purchased
      case .success(.unverified):
        return .failed("The App Store purchase couldn’t be verified. Try restoring purchases.")
      case .pending:
        pending.insert(product)
        return .pending
      case .userCancelled:
        return .cancelled
      @unknown default:
        return .failed("The App Store couldn’t complete this purchase.")
      }
    } catch {
      return .failed("The App Store couldn’t complete this purchase. Please try again.")
    }
  }

  func restore() async -> LocalizedStringResource? {
    guard !isRestoring, activePurchase == nil else { return nil }
    isRestoring = true
    defer { isRestoring = false }
    do {
      try await AppStore.sync()
      await refreshEntitlements()
      return owned.isEmpty ? "No restorable purchases were found." : "Your purchases are available again."
    } catch {
      return "Your purchases couldn’t be restored. Please try again."
    }
  }

  func refreshEntitlements() async {
    let revision = entitlementRevision
    var current: Set<ShopProduct> = []
    for await result in Transaction.currentEntitlements {
      if case .verified(let transaction) = result,
         transaction.revocationDate == nil,
         transaction.productType == .nonConsumable,
         let product = ShopProduct(id: transaction.productID), !product.isTip {
        current.insert(product)
      }
    }
    guard revision == entitlementRevision else { return }
    owned = current
    pending.subtract(current)
    #if os(iOS)
    MessagesStageSettings.publishCast(availablePerformers)
    #endif
  }

  private func deliver(_ transaction: Transaction) async {
    guard let product = ShopProduct(id: transaction.productID) else { return }
    pending.remove(product)
    if !product.isTip, transaction.productType == .nonConsumable {
      entitlementRevision += 1
      if transaction.revocationDate == nil {
        owned.insert(product)
      } else {
        owned.remove(product)
      }
      #if os(iOS)
      MessagesStageSettings.publishCast(availablePerformers)
      #endif
    }
    await transaction.finish()
  }

  enum PurchaseOutcome {
    case purchased, pending, cancelled
    case failed(LocalizedStringResource)
  }
}
