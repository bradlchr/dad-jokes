import AVFoundation

@MainActor
final class AudiencePlayer {
  private let file: AVAudioFile
  private let engine = AVAudioEngine()
  private let player = AVAudioPlayerNode()

  init(bundle: Bundle = .main) throws {
    guard let url = bundle.url(forResource: "StageAudience", withExtension: "m4a") else {
      throw CocoaError(.fileNoSuchFile)
    }
    file = try AVAudioFile(forReading: url)
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
    player.volume = 0.72
  }

  func play(onFinished: (@Sendable () -> Void)? = nil) throws {
    player.stop()
    file.framePosition = 0
    if !engine.isRunning { try engine.start() }
    player.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { _ in onFinished?() }
    player.play()
  }

  func stop() {
    player.stop()
    engine.stop()
  }
}
