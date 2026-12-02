import AVFoundation
import Observation

@MainActor
@Observable
final class MessagesStagePlayback {
  private(set) var line: Line?
  private(set) var isPlaying = false
  private(set) var reaction = 0

  private let audio = StageAudio()
  @ObservationIgnored private var runID: UUID?
  @ObservationIgnored private var beatTask: Task<Void, Never>?

  var isNarrating: Bool { audio.isSpeaking && audio.voiceSource != nil && line?.audience != true }

  func play(_ joke: Joke, performer: StagePerformer) {
    stop()
    let run = UUID()
    runID = run
    isPlaying = true
    var voice = StageVoice.select(for: joke, performer: performer)
    if !voice.canNarrate { voice.systemVoice = AVSpeechSynthesisVoice(language: voice.languageTag) }
    speak(Line.script(for: joke), at: 0, with: voice, performer: performer, run: run)
  }

  func stop() {
    let wasPlaying = runID != nil
    runID = nil
    beatTask?.cancel()
    beatTask = nil
    isPlaying = false
    audio.stop()
    if wasPlaying {
      try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
  }

  private func speak(_ script: [Line], at index: Int, with voice: StageVoice,
                     performer: StagePerformer, run: UUID) {
    guard runID == run else { return }
    let current = script[index]
    line = current
    let afterSpeech: () -> Void = { [weak self] in
      self?.advance(script, after: index, with: voice, performer: performer, run: run)
    }
    if current.audience {
      audio.speakAudience(current.text, completion: afterSpeech)
    } else {
      audio.speak(current.text, using: voice, delivery: current.delivery, completion: afterSpeech)
    }
  }

  private func advance(_ script: [Line], after index: Int, with voice: StageVoice,
                       performer: StagePerformer, run: UUID) {
    guard runID == run else { return }
    let next = index + 1
    if script.indices.contains(next) {
      let beat = script[next].delivery == .punchline ? performer.punchlineBeat : .milliseconds(230)
      beatTask = Task { [weak self] in
        do { try await Task.sleep(for: beat) } catch { return }
        self?.speak(script, at: next, with: voice, performer: performer, run: run)
      }
    } else {
      isPlaying = false
      reaction += 1
      audio.playAudience { [weak self] in
        Task { @MainActor in
          guard let self, self.runID == run else { return }
          self.stop()
        }
      }
    }
  }

  struct Line {
    var text: String
    var delivery: StageDelivery
    var audience: Bool { delivery == .audience }

    static func script(for joke: Joke) -> [Self] {
      if let routine = joke.knockKnock {
        let turns = routine.turns
        return turns.enumerated().map { index, turn in
          let delivery: StageDelivery
          if turn.speaker == .audience {
            delivery = .audience
          } else {
            delivery = index == turns.count - 1 ? .punchline : .knockCue
          }
          return Self(text: turn.text, delivery: delivery)
        }
      }
      guard joke.hasPunchline else { return [Self(text: joke.setup, delivery: .oneLiner)] }
      return [Self(text: joke.setup, delivery: .setup), Self(text: joke.punchline, delivery: .punchline)]
    }
  }
}
