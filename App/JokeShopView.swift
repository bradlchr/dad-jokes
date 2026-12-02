import SwiftUI

enum JokeShopDestination: Hashable, Identifiable {
  case tipJar, jokePacks, pack(JokePack)

  var id: Self { self }
  var title: String {
    switch self {
    case .tipJar: String(localized: "Tip Jar")
    case .jokePacks: String(localized: "Joke Packs")
    case .pack(let pack): pack.title
    }
  }
}

struct JokeShopView: View {
  var destination: JokeShopDestination
  var library: JokeLibrary

  @Environment(JokeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var thanked = false

  var body: some View {
    NavigationStack {
      Group {
        if case .pack(let pack) = destination {
          JokePackDetail(pack: pack, library: library)
        } else {
          shopForm
        }
      }
      .navigationTitle(destination.title)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark", role: .cancel) { dismiss() }
            .labelStyle(.iconOnly)
        }
      }
    }
    .task { await store.loadProducts() }
    #if os(macOS)
    .frame(minWidth: 460, idealWidth: 540, minHeight: 460, idealHeight: 580)
    #endif
  }

  private var shopForm: some View {
    Form {
      if destination == .tipJar {
        Section {
          VStack(alignment: .leading, spacing: 9) {
            Text(thanked ? "Thanks for the tip!" : "Enjoying Dad Jokes?")
              .font(.system(.title2, design: .serif).weight(.bold))
              .accessibilityAddTraits(.isHeader)
            Text(thanked
                 ? "Your support helps keep the jokes coming."
                 : "An optional tip helps support Dad Jokes and future updates.")
              .foregroundStyle(.secondary)
          }
          .padding(.vertical, 12)
        }
        Section("Leave a Tip") {
          if store.products.isEmpty && store.hasLoaded {
            ContentUnavailableView {
              Label("Tips Are Unavailable", systemImage: "heart")
            } description: {
              Text("App Store prices couldn’t be loaded.")
            } actions: {
              Button("Try Again") { Task { await store.loadProducts(force: true) } }
            }
          } else {
            ForEach(ShopProduct.tips) { tip in
              StorePurchaseButton(product: tip) { thanked = true }
            }
          }
        }
      } else {
        Section {
          ForEach(store.availablePacks) { pack in
            NavigationLink {
              JokePackDetail(pack: pack, library: library)
            } label: {
              HStack(spacing: 14) {
                Image(pack.artwork)
                  .resizable()
                  .scaledToFit()
                  .frame(width: 54, height: 54)
                  .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                  Text(verbatim: pack.title)
                    .font(.headline)
                  Text(verbatim: pack.blurb)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                  Text(store.owned.contains(pack.product) ? "Purchased" : "\(pack.jokeCount) jokes")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                }
              }
              .padding(.vertical, 5)
            }
          }
        } footer: {
          Text("Preview a few jokes in each pack. Purchased jokes can be added to your library.")
        }
        Section { RestorePurchasesButton() }
      }
    }
    .formStyle(.grouped)
  }
}

private struct JokePackDetail: View {
  var pack: JokePack
  var library: JokeLibrary

  @Environment(JokeStore.self) private var store
  @State private var message: LocalizedStringResource?
  @State private var importTask: Task<Void, Never>?

  var body: some View {
    Form {
      Section {
        VStack(alignment: .leading, spacing: 6) {
          Text(verbatim: pack.blurb)
            .font(.headline)
          Text("\(pack.jokeCount) jokes")
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        if importTask != nil {
          ProgressView("Adding to Library…")
        } else if store.owned.contains(pack.product) {
          Button("Add to Library", systemImage: "plus", action: addPack)
            .disabled(pack.jokeCount == 0)
        } else if pack.jokeCount > 0 {
          StorePurchaseButton(product: pack.product, purchased: addPack)
        }
        if let message {
          Text(message)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.updatesFrequently)
        }
      }
      Section("Preview Jokes") {
        ForEach(pack.previewJokes) { joke in
          DisclosureGroup(joke.knockKnock != nil ? "Knock, knock! \(joke.setup) is at the door." : joke.setup) {
            Text(joke.text)
              .font(.callout)
              .textSelection(.enabled)
              .padding(.vertical, 4)
          }
        }
      }
    }
    .formStyle(.grouped)
    .navigationTitle(pack.title)
    .onDisappear { importTask?.cancel() }
  }

  private func addPack() {
    guard store.owned.contains(pack.product), importTask == nil else { return }
    message = nil
    importTask = Task {
      defer { importTask = nil }
      let jokes: [Joke]
      do {
        jokes = try await store.purchasedJokes(in: pack)
      } catch {
        if !Task.isCancelled { message = "The jokes couldn’t be downloaded. Try Add to Library again." }
        return
      }
      guard !Task.isCancelled else { return }
      do {
        let count = try library.addPurchasedJokes(pack, jokes: jokes)
        message = count > 0 ? "Added \(count) jokes to your library." : "These jokes are already in your library."
      } catch {
        message = "The library couldn’t be saved. Try Add to Library again."
      }
    }
  }
}
