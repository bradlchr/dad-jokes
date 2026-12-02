#if os(iOS) && arch(arm64)
import Foundation
import MediaPipeTasksAudio
import OSLog

public actor EdgeSpeech {
  public static let shared = EdgeSpeech()

  private static let logger = Logger(subsystem: "com.mimikmeapps.dadjokes", category: "Kokoro")
  private var runtime: Runtime?

  public func speak(_ text: String, voiceID: String, model: URL, beat: Double) throws -> SpeechSamples {
    try Task.checkCancellation()
    let delegate: TTSHardwareDelegate = runtime?.model == model ? runtime?.delegate ?? .gpu : .gpu
    do {
      return try synthesize(text, voiceID: voiceID, model: model, delegate: delegate, beat: beat)
    } catch {
      try Task.checkCancellation()
      guard delegate == .gpu else { throw error }
      Self.logger.error("Kokoro Metal synthesis failed. Retrying on the CPU: \(error.localizedDescription, privacy: .private)")
      runtime = nil
      return try synthesize(text, voiceID: voiceID, model: model, delegate: .cpu, beat: beat)
    }
  }

  private func synthesize(_ text: String, voiceID: String, model: URL,
                          delegate: TTSHardwareDelegate, beat: Double) throws -> SpeechSamples {
    let usesGPU = delegate == .gpu
    let engine: TextToSpeech
    if let runtime, runtime.model == model, runtime.delegate == delegate {
      engine = runtime.engine
    } else {
      let cache = URL.cachesDirectory
        .appending(path: "Kokoro", directoryHint: .isDirectory)
        .appending(path: usesGPU ? "Metal" : "CPU", directoryHint: .isDirectory)
      try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
      engine = try TextToSpeech(options: TextToSpeechOptions(
        baseOptions: TTSBaseOptions(modelAssetPath: model.path, delegate: delegate),
        cacheDirectory: cache.path
      ))
      runtime = Runtime(model: model, delegate: delegate, engine: engine)
    }
    let clauses = text.split(separator: "…")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    let options = SynthesisOptions(voiceId: voiceID)
    var samples: [Float] = []
    var sampleRate = 0
    for clause in clauses {
      try Task.checkCancellation()
      let output = try engine.synthesize(clause, options: options)
      guard output.sampleRateHz > 0, sampleRate == 0 || sampleRate == output.sampleRateHz,
            output.samples.allSatisfy(\.isFinite),
            output.samples.contains(where: { abs($0) > 0.001 }) else {
        throw CocoaError(.coderInvalidValue)
      }
      sampleRate = output.sampleRateHz
      if !samples.isEmpty { samples.append(contentsOf: repeatElement(0, count: Int(beat * Double(sampleRate)))) }
      samples.append(contentsOf: output.samples)
    }
    try Task.checkCancellation()
    guard !samples.isEmpty else { throw CocoaError(.coderInvalidValue) }
    return SpeechSamples(samples: samples, sampleRate: sampleRate, usesGPU: usesGPU)
  }

  public struct SpeechSamples: Sendable {
    public var samples: [Float]
    public var sampleRate: Int
    public var usesGPU: Bool
  }

  private struct Runtime {
    var model: URL
    var delegate: TTSHardwareDelegate
    var engine: TextToSpeech
  }
}
#endif
