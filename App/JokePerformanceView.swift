import Accessibility
import AVFoundation
import SwiftUI

struct JokePerformanceView: View {
  var performance: JokePerformance
  var library: JokeLibrary
  var anotherJoke: (() -> Void)?

  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage("stage-audio-enabled") private var soundEnabled = true
  @State private var revealed = false
  @State private var setupFinished = false
  @State private var setupEndedAt: ContinuousClock.Instant?
  @State private var reaction = 0
  @State private var didAutoplay = false
  @State private var audio = StageAudio()
  @State private var beatTask: Task<Void, Never>?
  @State private var voice: StageVoice?
  @State private var showsVoiceHelp = false
  @State private var savedFromStage = false
  @State private var showsSaveError = false
  @State private var nextKnockTurn = 0
  @State private var visibleKnockTurn = 0
  @State private var didComplete = false
  @State private var replayPose: StagePose?

  private let golden = Color(red: 1, green: 0.84, blue: 0.47)
  private let velvet = Color(red: 0.09, green: 0.04, blue: 0.15)
  private let cream = Color(red: 1, green: 0.95, blue: 0.83)
  private var joke: Joke { library.currentVersion(of: performance.joke) }

  var body: some View {
    NavigationStack {
      DuoLayout { size in
        let artHeight = max(155, min(size.height * 0.43, 410))
        ScrollView {
          VStack(spacing: 0) {
            speechBubble
              .padding(.horizontal, 22)
              .zIndex(1)
            set.frame(height: artHeight)
            controls
              .padding(.horizontal, 20)
              .padding(.top, 17)
              .padding(.bottom, 22)
          }
          .frame(maxWidth: 710)
          .frame(maxWidth: .infinity, minHeight: size.height, alignment: .center)
        }
      } primary: { _ in
        set
      } secondary: { size in
        ScrollView {
          VStack(spacing: 24) {
            speechBubble
            controls
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity, minHeight: size.height)
        }
      }
      .background(velvet.ignoresSafeArea())
      .navigationTitle("Dad Jokes Live")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close stage", systemImage: "xmark") { dismiss() }
            .labelStyle(.iconOnly)
            .keyboardShortcut(.cancelAction)
        }
        ToolbarItemGroup(placement: .primaryAction) {
          if !library.hasCopy(of: joke) {
            Button("Add to Library", systemImage: "plus", action: saveJoke)
              .labelStyle(.iconOnly)
              .help("Add to Library")
          }
          Button(soundEnabled ? "Mute stage" : "Unmute stage",
                 systemImage: soundEnabled ? "speaker.wave.2" : "speaker.slash") { soundEnabled.toggle() }
            .labelStyle(.iconOnly)
            .accessibilityValue(soundEnabled ? "Sound on" : "Sound off")
        }
      }
    }
    .preferredColorScheme(.dark)
    .tint(golden)
    .onDisappear { stopPerformance() }
    .task {
      refreshVoice()
      guard performance.autoplay, soundEnabled, !didAutoplay else { return }
      didAutoplay = true
      perform()
    }
    .onChange(of: scenePhase) {
      if scenePhase == .active { refreshVoice() } else { stopPerformance() }
    }
    .onChange(of: joke) { old, new in
      guard old.text != new.text || old.kind != new.kind else { return }
      stopPerformance()
      setupFinished = false
      setupEndedAt = nil
      revealed = false
      reaction = 0
      nextKnockTurn = 0
      visibleKnockTurn = 0
      refreshVoice()
    }
    .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)) { _ in
      refreshVoice()
    }
    .onChange(of: soundEnabled) { if !soundEnabled { stopPerformance() } }
    .sheet(isPresented: $showsVoiceHelp) {
      if let voice { StageVoiceHelp(language: voice.languageName) }
    }
    .alert("Couldn’t Add Joke", isPresented: $showsSaveError) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Try adding this joke to your library again.")
    }
  }

  private var set: some View {
    StageSet(performer: performance.performer, pose: replayPose ?? performance.pose, reaction: reaction,
             speaking: audio.isSpeaking && audio.voiceSource != nil && knockTurn?.speaker != .audience)
  }

  private var knockTurn: KnockKnock.Turn? { joke.knockKnock?.turns[visibleKnockTurn] }

  private var audiencePrompt: String? {
    guard nextKnockTurn == 1 || nextKnockTurn == 3 else { return nil }
    return joke.knockKnock?.turns[nextKnockTurn].text
  }

  private var bubbleTitle: LocalizedStringKey {
    if revealed { return "PUNCHLINE" }
    if let knockTurn { return knockTurn.speaker == .audience ? "THE AUDIENCE" : "KNOCK-KNOCK" }
    return joke.hasPunchline ? "THE SETUP" : "ONE-LINER"
  }

  private var speechBubble: some View {
    VStack(spacing: 8) {
      Text(bubbleTitle)
        .font(.caption2.weight(.heavy))
        .tracking(2)
        .foregroundStyle(Color(red: 0.39, green: 0.21, blue: 0.34))
        .accessibilityHidden(true)
      Text(knockTurn?.text ?? (revealed ? joke.punchline : joke.setup))
        .font(.system(.title2, design: .serif).weight(.bold))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
        .contentTransition(.opacity)
    }
    .foregroundStyle(velvet)
    .frame(maxWidth: 470)
    .padding(.horizontal, 20)
    .padding(.vertical, 17)
    .background(cream, in: .rect(cornerRadius: 21))
    .background(alignment: .bottom) {
      BubbleTail().fill(cream)
        .frame(width: 23, height: 15)
        .offset(y: 11)
        .accessibilityHidden(true)
    }
  }

  private var controls: some View {
    VStack(spacing: 8) {
      if reaction > 0 {
        Label("The crowd laughs!", systemImage: "hands.clap.fill")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(golden)
          .transition(.opacity)
      }
      Button(action: perform) {
        Label {
          if let audiencePrompt { Text(audiencePrompt) }
          else { Text(setupFinished ? "Hear the Punchline" : "Play") }
        } icon: {
          Image(systemName: audiencePrompt != nil ? "bubble.left.and.bubble.right" : setupFinished ? "mic.fill" : "play.fill")
        }
          .contentTransition(.opacity)
          .font(.body.weight(.bold))
          .multilineTextAlignment(.center)
          .padding(.vertical, 13)
          .padding(.horizontal, 22)
          .frame(maxWidth: 370, minHeight: 48)
          .foregroundStyle(velvet)
          .background(golden, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityHint(audiencePrompt == nil ? "" : "The audience says this line, then the dad responds.")
      .disabled(audio.isSpeaking || beatTask != nil)
      .opacity(audio.isSpeaking || beatTask != nil ? 0.65 : 1)
      if savedFromStage {
        Label("Added to Library", systemImage: "checkmark")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(golden)
      }
      if soundEnabled, knockTurn?.speaker != .audience,
         let source = audio.voiceSource {
        Text(source.name)
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      if reaction > 0, let anotherJoke {
        Button("Another joke", systemImage: "shuffle", action: anotherJoke)
          .buttonStyle(.bordered)
          .tint(cream)
      }
      if soundEnabled, let voice, !voice.isHighQuality {
        Button("Download a better voice", systemImage: "arrow.down.circle") {
          stopPerformance()
          showsVoiceHelp = true
        }
        .font(.footnote.weight(.semibold))
        .buttonStyle(.borderless)
        .tint(cream)
        .padding(.vertical, 8)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func saveJoke() {
    guard !library.hasCopy(of: joke) else { return }
    if library.addIfNew(joke) {
      savedFromStage = true
      AccessibilityNotification.Announcement("Added to Library").post()
    } else {
      showsSaveError = true
    }
  }

  private func refreshVoice() {
    voice = StageVoice.select(for: joke, performer: performance.performer)
  }

  private func perform() {
    if let knock = joke.knockKnock {
      let turns = knock.turns
      if nextKnockTurn == turns.count {
        nextKnockTurn = 0
        replayPose = StagePose.next(for: performance.performer)
        didComplete = false
      }
      withAnimation(reduceMotion ? nil : .smooth) { reaction = 0 }
      deliverKnockTurn(nextKnockTurn, turns: turns)
      return
    }
    let isPunchline = joke.hasPunchline && setupFinished
    if !joke.hasPunchline, didComplete {
      replayPose = StagePose.next(for: performance.performer)
      didComplete = false
    }
    let performer = performance.performer
    withAnimation(reduceMotion ? nil : .smooth) { reaction = 0 }

    let remainingBeat = setupEndedAt.map { performer.punchlineBeat - $0.duration(to: .now) } ?? .zero
    if isPunchline, !revealed, soundEnabled, voice?.canNarrate == true, remainingBeat > .zero {
      afterBeat(remainingBeat) { deliver(isPunchline: true) }
    } else {
      deliver(isPunchline: isPunchline)
    }
  }

  private func deliverKnockTurn(_ index: Int, turns: [KnockKnock.Turn]) {
    let turn = turns[index]
    let isFinal = index == turns.count - 1
    withAnimation(reduceMotion ? nil : .smooth) {
      visibleKnockTurn = index
      revealed = isFinal
    }
    let finished = {
      if isFinal {
        nextKnockTurn = turns.count
        if soundEnabled { afterBeat(.milliseconds(170), action: respond) } else { respond() }
      } else if turn.speaker == .audience {
        if soundEnabled {
          let pause: Duration = index == 3 ? performance.performer.punchlineBeat : .milliseconds(145)
          afterBeat(pause) { deliverKnockTurn(index + 1, turns: turns) }
        } else {
          deliverKnockTurn(index + 1, turns: turns)
        }
      } else {
        nextKnockTurn = index + 1
      }
    }
    if soundEnabled, turn.speaker == .audience {
      audio.speakAudience(turn.text, completion: finished)
    } else if soundEnabled, let voice, voice.canNarrate {
      audio.speak(JokeSpeech.spokenLine(turn.text, prepared: nil), using: voice,
                  delivery: isFinal ? .punchline : .knockCue, completion: finished)
    } else {
      if turn.speaker == .dad { AccessibilityNotification.Announcement(turn.text).post() }
      finished()
    }
  }

  private func deliver(isPunchline: Bool) {
    let isSetup = joke.hasPunchline && !isPunchline
    let line = isPunchline ? joke.punchline : joke.setup
    withAnimation(reduceMotion ? nil : .smooth) { revealed = isPunchline }

    let finished = {
      if isSetup {
        setupEndedAt = .now
        withAnimation(reduceMotion ? nil : .snappy) { setupFinished = true }
      } else if soundEnabled {
        afterBeat(.milliseconds(170), action: respond)
      } else {
        respond()
      }
    }
    if soundEnabled, let narration = voice, narration.canNarrate {
      let prepared = isPunchline ? joke.narration?.punchline : joke.narration?.setup
      let delivery: StageDelivery = isSetup ? .setup : isPunchline ? .punchline : .oneLiner
      audio.speak(JokeSpeech.spokenLine(line, prepared: prepared), using: narration,
                  delivery: delivery, completion: finished)
    } else {
      AccessibilityNotification.Announcement(line).post()
      finished()
    }
  }

  private func afterBeat(_ duration: Duration, action: @escaping @MainActor () -> Void) {
    beatTask?.cancel()
    beatTask = Task { @MainActor in
      do { try await Task.sleep(for: duration) } catch { return }
      guard !Task.isCancelled else { return }
      beatTask = nil
      action()
    }
  }

  private func stopPerformance() {
    beatTask?.cancel()
    beatTask = nil
    audio.stop()
  }

  private func respond() {
    if !didComplete {
      didComplete = true
      JokeReview.shared.record(.performed)
    }
    if soundEnabled { audio.playAudience() }
    withAnimation(reduceMotion ? nil : .snappy) { reaction += 1 }
  }
}

private struct BubbleTail: Shape {
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
      path.closeSubpath()
    }
  }
}
