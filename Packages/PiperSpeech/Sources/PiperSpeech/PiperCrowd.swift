import Foundation

enum PiperCrowd {
  struct Voice {
    var speaker: Int32
    var pace: Float
    var offset: Int
    var pan: Float
    var level: Float
  }

  static let voices: [Voice] = [
    Voice(speaker: 245, pace: 1.00, offset: 0, pan: 0.02, level: 1.00),
    Voice(speaker: 105, pace: 1.02, offset: 17, pan: -0.56, level: 0.82),
    Voice(speaker: 421, pace: 0.97, offset: 29, pan: 0.62, level: 0.72),
    Voice(speaker: 278, pace: 1.06, offset: 46, pan: 0.35, level: 0.61),
    Voice(speaker: 711, pace: 1.03, offset: 61, pan: -0.78, level: 0.66),
    Voice(speaker: 159, pace: 0.95, offset: 80, pan: 0.78, level: 0.56),
    Voice(speaker: 65, pace: 1.05, offset: 103, pan: -0.32, level: 0.53),
    Voice(speaker: 827, pace: 0.98, offset: 126, pan: 0.18, level: 0.52)
  ]

  static func mix(_ takes: [(Voice, [Float])], sampleRate: Int) -> [[Float]] {
    let people = takes.compactMap { (voice, samples) -> (Voice, ArraySlice<Float>)? in
      guard samples.allSatisfy(\.isFinite),
            let audibleStart = samples.firstIndex(where: { abs($0) > 0.012 }) else { return nil }
      let start = max(0, audibleStart - sampleRate / 160)
      return (voice, samples[start...])
    }
    guard people.count > 1 else { return [] }

    let reflection = sampleRate * 43 / 1_000
    let length = people.map { $0.1.count + $0.0.offset * sampleRate / 1_000 }.max() ?? 0
    var left = [Float](repeating: 0, count: length + reflection)
    var right = left
    for (voice, samples) in people {
      let start = voice.offset * sampleRate / 1_000
      let leftGain = voice.level * sqrt((1 - voice.pan) * 0.5)
      let rightGain = voice.level * sqrt((1 + voice.pan) * 0.5)
      for (index, sample) in samples.enumerated() {
        let frame = start + index
        left[frame] += sample * leftGain
        right[frame] += sample * rightGain
        left[frame + reflection] += sample * rightGain * 0.13
        right[frame + reflection] += sample * leftGain * 0.13
      }
    }
    let peak = zip(left, right).reduce(Float.zero) { max($0, abs($1.0), abs($1.1)) }
    guard peak > 0 else { return [] }
    let gain = min(0.84 / peak, 1)
    return [left.map { $0 * gain }, right.map { $0 * gain }]
  }
}
