import AVFoundation
import SwiftUI

struct MessagesStageView: View {
  var joke: Joke
  var canSave = false
  var close: () -> Void

  @Environment(\.scenePhase) private var scenePhase
  @State private var audio = MessagesStagePlayback()
  @State private var performer = MessagesStageSettings.performer()
  @State private var pose = StagePose.original
  @State private var didAutoplay = false

  private let gold = Color(red: 1, green: 0.84, blue: 0.47)
  private let velvet = Color(red: 0.09, green: 0.04, blue: 0.15)
  private let cream = Color(red: 1, green: 0.95, blue: 0.83)

  private var caption: String { audio.line?.text ?? joke.knockKnock?.turns.first?.text ?? joke.setup }

  var body: some View {
    ScrollView {
      VStack(spacing: 12) {
        HStack {
          Text("Dad Jokes Live")
            .font(.system(.title2, design: .serif, weight: .heavy))
            .foregroundStyle(gold)
            .accessibilityAddTraits(.isHeader)
          Spacer()
          Button("Close Stage", systemImage: "xmark", action: close)
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .buttonStyle(.bordered)
        }

        Text(caption)
          .font(.system(.title3, design: .serif, weight: .bold))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .contentTransition(.opacity)
          .accessibilityLabel(audio.line?.audience == true ? Text("Audience, \(caption)") : Text(caption))
          .padding(14)
          .frame(maxWidth: 460)
          .foregroundStyle(velvet)
          .background(cream, in: .rect(cornerRadius: 17))

        StageSet(performer: performer, pose: pose, reaction: audio.reaction,
                 speaking: audio.isNarrating, artBundle: StageAudio.assets)
          .frame(height: 246)
          .clipShape(.rect(cornerRadius: 20))

        Button(audio.isPlaying ? "Stop" : audio.reaction > 0 ? "Play Again" : "Play Joke",
               systemImage: audio.isPlaying ? "stop.fill" : "play.fill") {
          if audio.isPlaying { audio.stop() } else { play() }
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .foregroundStyle(velvet)
        if canSave {
          MessagesSaveJokeButton(joke: joke)
            .foregroundStyle(gold)
        }
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 12)
      .frame(maxWidth: 520)
      .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(velvet)
    .tint(gold)
    .onDisappear { audio.stop() }
    .onChange(of: scenePhase) { if scenePhase != .active { audio.stop() } }
    .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { event in
      if event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
        audio.stop()
      }
    }
    .task {
      guard !didAutoplay else { return }
      didAutoplay = true
      play()
    }
  }

  private func play() {
    pose = StagePose.next(for: performer)
    audio.play(joke, performer: performer)
  }
}
