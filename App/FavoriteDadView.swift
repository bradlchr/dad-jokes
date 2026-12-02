import SwiftUI

struct FavoriteDadView: View {
  @Binding var preference: String
  @State private var visibleDad: StagePerformer?
  @State private var audio = StageAudio()
  @State private var sampleBeat: Task<Void, Never>?
  #if os(iOS) && arch(arm64)
  @State private var hasKokoro = KokoroModel.isInstalled
  @State private var showsKokoroConsent = false
  @State private var downloadsKokoro = false
  @State private var kokoroFailed = false
  #endif
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(JokeStore.self) private var store

  private let velvet = Color(red: 0.09, green: 0.04, blue: 0.15)
  private let gold = Color(red: 1, green: 0.84, blue: 0.47)
  private var dad: StagePerformer { visibleDad ?? .martin }
  private var isAuditioning: Bool { audio.isSpeaking || sampleBeat != nil }

  init(preference: Binding<String>, startingAt: StagePerformer? = nil) {
    _preference = preference
    _visibleDad = State(initialValue: startingAt ?? StagePerformer(rawValue: preference.wrappedValue) ?? .martin)
  }

  var body: some View {
    NavigationStack {
      DuoLayout { size in
        ScrollView {
          VStack(spacing: 17) {
            stage(height: min(390, max(175, size.height * 0.56)))
            choices
          }
          .frame(maxWidth: 650)
          .padding(.bottom, 24)
          .frame(maxWidth: .infinity, minHeight: size.height, alignment: .center)
        }
      } primary: { size in
        stage(height: size.height)
      } secondary: { size in
        ScrollView {
          choices
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: size.height)
        }
      }
      .background(velvet.ignoresSafeArea())
      .navigationTitle("Favorite Dad")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") { dismiss() }
            .labelStyle(.iconOnly)
            .keyboardShortcut(.cancelAction)
        }
      }
    }
    .preferredColorScheme(.dark)
    .tint(gold)
    .onChange(of: visibleDad) { stopSample() }
    .onChange(of: scenePhase) { if scenePhase != .active { stopSample() } }
    .onDisappear { stopSample() }
    .task { await store.loadProducts() }
    #if os(iOS) && arch(arm64)
    .task(id: downloadsKokoro) {
      guard downloadsKokoro else { return }
      do {
        try await KokoroModel.download()
        hasKokoro = true
      } catch {
        if !Task.isCancelled { kokoroFailed = true }
      }
      if !Task.isCancelled { downloadsKokoro = false }
    }
    .alert("Voice Download Unavailable", isPresented: $kokoroFailed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Try the download again later. The bundled voice is still available.")
    }
    .confirmationDialog("Download Kokoro Voices?", isPresented: $showsKokoroConsent, titleVisibility: .visible) {
      Button("Download 295 MB") { downloadsKokoro = true }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Voice generation happens on your device. Google MediaPipe sends performance and usage metrics to Google. You can keep using the bundled voices without the download.")
    }
    #endif
    #if os(macOS)
    .frame(minWidth: 480, minHeight: 560)
    #endif
  }

  private func stage(height: CGFloat) -> some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: 0) {
        ForEach(StagePerformer.allCases, id: \.self) { performer in
          StageSet(performer: performer, reaction: 0,
                   speaking: performer == dad && audio.isSpeaking && audio.voiceSource != nil)
            .containerRelativeFrame(.horizontal)
            .accessibilityHidden(performer != dad)
            .id(performer)
        }
      }
      .scrollTargetLayout()
    }
    .scrollTargetBehavior(.paging)
    .scrollPosition(id: $visibleDad)
    .scrollIndicators(.hidden)
    .frame(height: height)
    .overlay {
      HStack {
        pager("Previous dad", symbol: "chevron.backward", step: -1)
          .keyboardShortcut(.leftArrow, modifiers: [])
        Spacer()
        pager("Next dad", symbol: "chevron.forward", step: 1)
          .keyboardShortcut(.rightArrow, modifiers: [])
      }
      .padding(.horizontal, 14)
    }
  }

  private func pager(_ title: LocalizedStringKey, symbol: String, step: Int) -> some View {
    let index = dad.voiceIndex + step
    return Button {
      withAnimation(reduceMotion ? nil : .snappy) { visibleDad = StagePerformer.allCases[index] }
    } label: {
      Label(title, systemImage: symbol)
        .labelStyle(.iconOnly)
        .frame(width: 44, height: 44)
        .background(.white.opacity(0.12), in: Circle())
    }
    .buttonStyle(.plain)
    .disabled(!StagePerformer.allCases.indices.contains(index))
    .opacity(StagePerformer.allCases.indices.contains(index) ? 1 : 0.38)
  }

  private var choices: some View {
    VStack(spacing: 12) {
      VStack(spacing: 5) {
        Text(dad.rawValue)
          .font(.system(.largeTitle, design: .serif).weight(.bold))
          .accessibilityAddTraits(.isHeader)
        Text("\(dad.voiceIndex + 1) of \(StagePerformer.allCases.count)")
          .font(.footnote.monospacedDigit())
          .foregroundStyle(.secondary)
          .accessibilityLabel("Dad \(dad.voiceIndex + 1) of \(StagePerformer.allCases.count)")
      }
      Text(dad.introduction)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      Button(isAuditioning ? "Stop Sample" : "Hear Voice Sample",
             systemImage: isAuditioning ? "stop.fill" : "speaker.wave.2", action: playSample)
        .buttonStyle(.bordered)
      if let source = audio.voiceSource {
        Text(source.name)
          .font(.footnote)
          .foregroundStyle(.secondary)
      } else if audio.isSpeaking {
        Text("Preparing voice sample…")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      if let product = dad.product, !store.owned.contains(product) {
        Text("Premium Dad")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(gold)
        #if os(iOS) && arch(arm64)
        Text(hasKokoro
             ? "Unlock \(dad.rawValue) to tell your jokes on stage."
             : "Download Kokoro voices to unlock \(dad.rawValue). One download covers the whole cast.")
          .font(.subheadline)
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
        if hasKokoro {
          StorePurchaseButton(product: product, purchased: stopSample)
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.35, green: 0.21, blue: 0.56))
        }
        #else
        Text("Purchase on iPhone or iPad after downloading Kokoro voices, then restore your purchase here.")
          .font(.footnote)
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
        #endif
        RestorePurchasesButton()
          .buttonStyle(.borderless)
      } else {
        Button {
          choose(dad.rawValue)
        } label: {
          Text(preference == dad.rawValue ? "\(dad.rawValue) is Your Favorite" : "Choose \(dad.rawValue)")
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(velvet)
            .background(gold, in: Capsule())
        }
        .buttonStyle(.plain)
      }
      #if os(iOS) && arch(arm64)
      if !hasKokoro {
        if downloadsKokoro {
          ProgressView("Downloading Kokoro Voices…")
          Button("Cancel Download", role: .cancel) { downloadsKokoro = false }
            .buttonStyle(.borderless)
        } else {
          Button("Download Kokoro Voices (295 MB)", systemImage: "arrow.down.circle") {
            stopSample()
            showsKokoroConsent = true
          }
          .buttonStyle(.borderless)
        }
      }
      #endif
      Button("Keep It Random", systemImage: "shuffle") { choose(StagePerformer.randomPreference) }
        .buttonStyle(.borderless)
        .padding(.vertical, 5)
    }
    .frame(maxWidth: 330)
    .padding(.horizontal, 22)
  }

  private func playSample() {
    if isAuditioning {
      stopSample()
      return
    }
    let performer = dad
    let audition = performer.audition
    let sample = Joke(setup: String(localized: audition.setup),
                      punchline: audition.punchline.map { String(localized: $0) } ?? "")
    let voice = StageVoice.select(for: sample, performer: performer)
    audio.speak(sample.setup, using: voice, delivery: sample.hasPunchline ? .setup : .sample) {
      guard sample.hasPunchline else { return }
      sampleBeat = Task { @MainActor in
        do { try await Task.sleep(for: performer.punchlineBeat) } catch { return }
        sampleBeat = nil
        guard !Task.isCancelled, dad == performer else { return }
        audio.speak(sample.punchline, using: voice, delivery: .punchline) {}
      }
    }
  }

  private func stopSample() {
    sampleBeat?.cancel()
    sampleBeat = nil
    audio.stop()
  }

  private func choose(_ selection: String) {
    preference = selection
    dismiss()
  }
}
