import StoreKit
import SwiftUI

struct StorePurchaseButton: View {
  var product: ShopProduct
  var purchased: () -> Void

  @Environment(JokeStore.self) private var store
  @State private var message: LocalizedStringResource?

  var body: some View {
    Group {
      if let item = store.products[product] {
        Button {
          Task {
            switch await store.purchase(product) {
            case .purchased: purchased()
            case .pending: message = "This purchase is waiting for approval."
            case .failed(let error): message = error
            case .cancelled: break
            }
          }
        } label: {
          if store.activePurchase == product {
            ProgressView()
              .accessibilityLabel("Contacting the App Store")
          } else if store.pending.contains(product) {
            Text("Awaiting Approval")
          } else {
            HStack {
              Text(verbatim: item.displayName)
              Spacer(minLength: 12)
              Text(item.displayPrice)
                .monospacedDigit()
            }
          }
        }
        .disabled(store.activePurchase != nil || store.isRestoring || store.pending.contains(product))
      } else if store.hasLoaded && !store.isLoading {
        Button("Reload App Store Prices") { Task { await store.loadProducts(force: true) } }
          .accessibilityHint("This purchase is currently unavailable.")
      } else {
        ProgressView("Loading Price")
      }
    }
    .alert("App Store", isPresented: Binding(
      get: { message != nil }, set: { if !$0 { message = nil } }
    ), presenting: message) { _ in
      Button("OK", role: .cancel) {}
    } message: { Text($0) }
  }
}

struct RestorePurchasesButton: View {
  @Environment(JokeStore.self) private var store
  @State private var message: LocalizedStringResource?

  var body: some View {
    Button("Restore Purchases") { Task { message = await store.restore() } }
      .disabled(store.isRestoring || store.activePurchase != nil)
      .alert("Restore Purchases", isPresented: Binding(
        get: { message != nil }, set: { if !$0 { message = nil } }
      ), presenting: message) { _ in
        Button("OK", role: .cancel) {}
      } message: { Text($0) }
  }
}
