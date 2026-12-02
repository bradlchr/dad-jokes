import SwiftUI

struct EncoreView: View {
  var library: JokeLibrary

  @AppStorage(StagePerformer.preferenceKey) private var favorite = StagePerformer.randomPreference
  @Environment(JokeStore.self) private var store
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var dadToPreview: StagePerformer?
  @State private var shop: JokeShopDestination?

  private let spotlight = Color(red: 1, green: 0.84, blue: 0.47)
  private let velvet = Color(red: 0.09, green: 0.04, blue: 0.15)

  var body: some View {
    DuoLayout { _ in
      browse {
        meetTheDads
        packs
        support
      }
    } primary: { _ in
      browse {
        meetTheDads
        support
      }
    } secondary: { _ in
      browse { packs }
    }
    .background(Color("Stage").ignoresSafeArea())
    .navigationTitle("Encore")
    .task { await store.loadProducts() }
    .sheet(item: $dadToPreview) { performer in
      FavoriteDadView(preference: $favorite, startingAt: performer)
    }
    .sheet(item: $shop) { destination in
      JokeShopView(destination: destination, library: library)
    }
  }

  private func browse<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24, content: content)
        .frame(maxWidth: 980)
        .padding(20)
        .frame(maxWidth: .infinity)
    }
    .refreshable { await store.refreshPacks() }
  }

  @ViewBuilder private var support: some View {
    tipJar
    RestorePurchasesButton()
      .frame(maxWidth: .infinity)
  }

  private var meetTheDads: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Meet the Encore dads")
        .font(.system(.title2, design: .serif).weight(.heavy))
        .foregroundStyle(spotlight)
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 180 : 121), spacing: 10)],
                spacing: 10) {
        ForEach(StagePerformer.encoreCast) { performer in
          dadPreview(performer)
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      RoundedRectangle(cornerRadius: 22)
        .fill(RadialGradient(colors: [Color(red: 0.33, green: 0.16, blue: 0.27), velvet],
                             center: .trailing, startRadius: 12, endRadius: 390))
    }
  }

  private func dadPreview(_ performer: StagePerformer) -> some View {
    Button {
      dadToPreview = performer
    } label: {
      VStack(spacing: 8) {
        Image(performer.image)
          .resizable()
          .scaledToFit()
          .frame(height: 92)
          .accessibilityHidden(true)
        Label(performer.rawValue, systemImage: "play.fill")
          .font(.subheadline.weight(.semibold))
          .multilineTextAlignment(.center)
          .foregroundStyle(spotlight)
      }
      .padding(9)
      .frame(maxWidth: .infinity)
      .background(.white.opacity(0.10), in: .rect(cornerRadius: 14))
      .contentShape(.rect(cornerRadius: 14))
    }
    .buttonStyle(.plain)
    .accessibilityHint("Opens the stage to hear a voice sample.")
  }

  private var packs: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Joke Packs")
        .font(.system(.title3, design: .serif).weight(.bold))
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 270 : 172), spacing: 12)],
                spacing: 12) {
        ForEach(store.availablePacks) { pack in
          Button {
            shop = .pack(pack)
          } label: {
            VStack(alignment: .leading, spacing: 7) {
              Image(pack.artwork)
                .resizable()
                .scaledToFit()
                .frame(width: 38, height: 38)
                .accessibilityHidden(true)
              Text(verbatim: pack.title)
                .font(.headline)
              Text(store.owned.contains(pack.product) ? "Purchased" : "\(pack.jokeCount) jokes")
                .font(.caption)
                .foregroundStyle(.secondary)
              Label("Preview", systemImage: "chevron.right")
                .labelStyle(.titleOnly)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
            }
            .frame(maxWidth: .infinity, minHeight: 125, alignment: .topLeading)
            .padding(14)
            .background(Color("StageSurface"), in: .rect(cornerRadius: 16))
            .contentShape(.rect(cornerRadius: 16))
          }
          .buttonStyle(.plain)
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  private var tipJar: some View {
    Button {
      shop = .tipJar
    } label: {
      HStack(spacing: 14) {
        Image(systemName: "heart")
          .font(.title3.weight(.medium))
          .foregroundStyle(.tint)
          .frame(width: 42, height: 42)
          .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text("Tip Jar").font(.headline)
          Text("Leave an optional tip to support future updates.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        Spacer(minLength: 6)
        Image(systemName: "chevron.forward")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color("StageSurface"), in: .rect(cornerRadius: 16))
      .contentShape(.rect(cornerRadius: 16))
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
  }
}
