import AVFoundation
import Observation
import OSLog
import PiperSpeech
#if os(iOS) && arch(arm64)
import EdgeSpeech
#endif

@MainActor
@Observable
final class StageAudio: NSObject, AVSpeechSynthesizerDelegate {
  private(set) var isSpeaking = false
  private(set) var voiceSource: VoiceSource?
  private static let logger = Logger(subsystem: "com.mimikmeapps.dadjokes", category: "StageSpeech")
  nonisolated private static let isExtension = Bundle.main.bundleURL.pathExtension == "appex"
  nonisolated static let assets = isExtension
    ? Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()) ?? .main
    : Bundle.main

  @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
  @ObservationIgnored private var currentUtterance: ObjectIdentifier?
  @ObservationIgnored private var afterSpeech: (() -> Void)?
  @ObservationIgnored private var audience: AudiencePlayer?
  @ObservationIgnored private var piperTask: Task<Void, Never>?
  @ObservationIgnored private var piperPlaybackID: UUID?
  @ObservationIgnored private var linePlayer: StageLinePlayer?

  override init() {
    super.init()
    synthesizer.delegate = self
    #if os(iOS)
    if Self.isExtension { synthesizer.usesApplicationAudioSession = true }
    #endif
  }

  func speak(_ text: String, using voice: StageVoice, delivery: StageDelivery, completion: @escaping () -> Void) {
    stop()
    prepareSession()
    let spoken = StageDelivery.spokenText(text, languageTag: voice.languageTag)
    let style = voice.performer?.deliveryStyle(for: delivery)
    let speed = delivery.pace * (style?.pace ?? 1)
    let pitch = delivery.pitch + (style?.pitch ?? 0)
    if let piper = voice.piper {
      speakWithStageVoice(spoken, as: piper, pace: speed, pitch: pitch, fallback: voice.systemVoice,
                          completion: completion)
    } else if let installed = voice.systemVoice {
      speakWithSystem(spoken, using: installed, pace: speed, pitch: pitch, completion: completion)
    } else {
      completion()
    }
  }

  func speakAudience(_ text: String, completion: @escaping () -> Void) {
    stop()
    prepareSession()
    let voice = StageVoice.audience
    let spoken = StageDelivery.spokenText(text, languageTag: voice.languageTag)
    let id = UUID()
    piperPlaybackID = id
    isSpeaking = true
    piperTask = Task { [weak self] in
      let preparation = Task.detached(priority: .userInitiated) {
        LocalPiper.engine?.synthesizeAudience(spoken) ?? []
      }
      let channels = await withTaskCancellationHandler {
        await preparation.value
      } onCancel: {
        preparation.cancel()
      }
      guard let self, !Task.isCancelled, piperPlaybackID == id else { return }
      if playLine(channels, sampleRate: PiperEngine.sampleRate, id: id, rate: 1, pitch: 0, completion: completion) {
        didStartPlayback(.piper, detail: "Audience crowd")
      } else {
        speak(text, using: voice, delivery: .audience, completion: completion)
      }
    }
  }

  private func speakWithSystem(_ text: String, using voice: AVSpeechSynthesisVoice, pace: Float, pitch: Float,
                               completion: @escaping () -> Void) {
    let utterance = AVSpeechUtterance(string: text)
    utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.98 * pace
    utterance.pitchMultiplier = pow(2, pitch / 1200)
    utterance.voice = voice
    currentUtterance = ObjectIdentifier(utterance)
    afterSpeech = completion
    isSpeaking = true
    synthesizer.speak(utterance)
    didStartPlayback(.system)
  }

  func playAudience(onFinished: (@Sendable () -> Void)? = nil) {
    prepareSession()
    if audience == nil { audience = try? AudiencePlayer(bundle: Self.assets) }
    do {
      guard let audience else { onFinished?(); return }
      try audience.play(onFinished: onFinished)
    } catch {
      onFinished?()
    }
  }

  func stop() {
    currentUtterance = nil
    afterSpeech = nil
    piperPlaybackID = nil
    piperTask?.cancel()
    piperTask = nil
    linePlayer?.stop()
    linePlayer = nil
    isSpeaking = false
    voiceSource = nil
    synthesizer.stopSpeaking(at: .immediate)
    audience?.stop()
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                     didFinish utterance: AVSpeechUtterance) {
    let id = ObjectIdentifier(utterance)
    Task { @MainActor in
      guard id == currentUtterance else { return }
      let completion = afterSpeech
      afterSpeech = nil
      currentUtterance = nil
      isSpeaking = false
      completion?()
    }
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                     didCancel utterance: AVSpeechUtterance) {
    let id = ObjectIdentifier(utterance)
    Task { @MainActor in
      guard id == currentUtterance else { return }
      afterSpeech = nil
      currentUtterance = nil
      isSpeaking = false
    }
  }

  private func speakWithStageVoice(_ text: String, as voice: PiperStageVoice, pace: Float, pitch: Float,
                                   fallback: AVSpeechSynthesisVoice?, completion: @escaping () -> Void) {
    let id = UUID()
    let requiresKnownWords = fallback != nil
    piperPlaybackID = id
    isSpeaking = true
    piperTask = Task { [weak self] in
      #if os(iOS) && arch(arm64)
      let kokoroID: String? = switch voice {
      case .martin: "am_adam"
      case .ravi: "am_liam"
      case .mateo: "am_fenrir"
      case .kenji: "am_santa"
      case .owen: "am_onyx"
      case .samir: "am_michael"
      case .gabriel: "am_puck"
      case .eli: "am_eric"
      case .audience: nil
      }
      if let kokoroID, KokoroModel.isInstalled {
        do {
          let model = try KokoroModel.playbackLocation()
          let clip = try await EdgeSpeech.shared.speak(text, voiceID: kokoroID, model: model, beat: voice.clausePause)
          guard !Task.isCancelled else { return }
          if self?.playLine([clip.samples], sampleRate: clip.sampleRate, id: id, rate: pace, pitch: pitch,
                            completion: completion) == true {
            self?.didStartPlayback(.kokoro, detail: "\(kokoroID), \(clip.usesGPU ? "Metal delegate" : "CPU delegate")")
            return
          }
          Self.logger.error("Kokoro audio was generated but playback could not start.")
        } catch {
          guard !Task.isCancelled else { return }
          Self.logger.error("Kokoro synthesis unavailable: \(error.localizedDescription, privacy: .private)")
        }
      }
      #endif
      guard !Task.isCancelled else { return }
      let samples = await Task.detached(priority: .userInitiated) {
        LocalPiper.engine?.synthesize(text, as: voice, pace: pace, requiresKnownWords: requiresKnownWords) ?? []
      }.value
      guard !Task.isCancelled else { return }
      self?.playPiperLine(samples, id: id, voice: voice, text: text, pace: pace, pitch: pitch,
                          fallback: fallback, completion: completion)
    }
  }

  private func playPiperLine(_ samples: [Float], id: UUID, voice: PiperStageVoice,
                             text: String, pace: Float, pitch: Float, fallback: AVSpeechSynthesisVoice?,
                             completion: @escaping () -> Void) {
    guard piperPlaybackID == id else { return }
    piperTask = nil
    if playLine([samples], sampleRate: PiperEngine.sampleRate, id: id, rate: 1, pitch: pitch, completion: completion) {
      didStartPlayback(.piper, detail: voice.rawValue)
    } else {
      Self.logger.info("Bundled stage voice could not read the full line. Checking the installed voice.")
      piperPlaybackID = nil
      isSpeaking = false
      if let fallback {
        speakWithSystem(text, using: fallback, pace: pace, pitch: pitch, completion: completion)
      } else {
        completion()
      }
    }
  }

  private func playLine(_ samples: [[Float]], sampleRate: Int, id: UUID, rate: Float, pitch: Float,
                        completion: @escaping () -> Void) -> Bool {
    guard piperPlaybackID == id,
          let player = try? StageLinePlayer(samples: samples, sampleRate: sampleRate, rate: rate, pitch: pitch) else { return false }
    piperTask = nil
    linePlayer = player
    player.play { [weak self] in
      Task { @MainActor [weak self] in
        guard let self, self.piperPlaybackID == id else { return }
        self.piperPlaybackID = nil
        self.linePlayer = nil
        self.isSpeaking = false
        completion()
      }
    }
    return true
  }

  private func didStartPlayback(_ source: VoiceSource, detail: String = "") {
    voiceSource = source
    Self.logger.info("Stage audio started: \(source.rawValue, privacy: .public) \(detail, privacy: .public)")
    #if DEBUG
    print("Stage audio started: \(source.rawValue) \(detail)")
    #endif
  }

  enum VoiceSource: String {
    case kokoro = "Kokoro"
    case piper = "Piper"
    case system = "Apple"

    var name: LocalizedStringResource {
      switch self {
      case .kokoro: "Kokoro voice"
      case .piper: "Bundled Piper voice"
      case .system: "Apple voice"
      }
    }
  }

  private func prepareSession() {
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    if Self.isExtension {
      try? session.setCategory(.playback, mode: .default, options: [.duckOthers])
    } else {
      try? session.setCategory(.ambient)
    }
    try? session.setActive(true)
    #endif
  }
}

private enum LocalPiper {
  static let engine: PiperEngine? = {
    let bundle = StageAudio.assets.builtInPlugInsURL?
      .appending(path: "Dad Jokes Voices.appex")
    return PiperEngine(in: bundle.flatMap(Bundle.init(url:)))
  }()
}

private final class StageLinePlayer {
  private let engine = AVAudioEngine()
  private let player = AVAudioPlayerNode()
  private let buffer: AVAudioPCMBuffer

  init(samples: [[Float]], sampleRate: Int, rate: Float, pitch: Float) throws {
    guard let count = samples.first?.count, count > 0,
          samples.allSatisfy({ $0.count == count }),
          let frames = AVAudioFrameCount(exactly: count),
          let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate),
                                     channels: AVAudioChannelCount(samples.count)),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
          let channels = buffer.floatChannelData else {
      throw CocoaError(.coderInvalidValue)
    }
    buffer.frameLength = frames
    for (index, samples) in samples.enumerated() {
      samples.withUnsafeBufferPointer { source in
        if let address = source.baseAddress { channels[index].update(from: address, count: count) }
      }
    }
    self.buffer = buffer
    engine.attach(player)
    if rate == 1, pitch == 0 {
      engine.connect(player, to: engine.mainMixerNode, format: format)
    } else {
      let prosody = AVAudioUnitTimePitch()
      prosody.rate = rate
      prosody.pitch = pitch
      engine.attach(prosody)
      engine.connect(player, to: prosody, format: format)
      engine.connect(prosody, to: engine.mainMixerNode, format: format)
    }
    try engine.start()
  }

  func play(completion: @escaping @Sendable () -> Void) {
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in completion() }
    player.play()
  }

  func stop() {
    player.stop()
    engine.stop()
  }
}
