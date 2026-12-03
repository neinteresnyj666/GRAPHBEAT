import AVFoundation
import Foundation

let graph = OstinatoAudioGraph()
let delayed = OstinatoAudioGraph.schedulingDelay(first: 9.99, now: 10)
precondition(abs(delayed - 0.035) < 0.000001)
precondition(OstinatoAudioGraph.schedulingDelay(first: 10.1, now: 10) == 0)
let rate = graph.format.sampleRate
let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
try graph.engine.enableManualRenderingMode(.offline, format: stereo, maximumFrameCount: 4096)
try graph.start()

let pcm = [Float](repeating: 0.25, count: 240)
try graph.load(id: 1, pcm: pcm.withUnsafeBytes { Data($0) }, rate: Int(rate))

func schedule(_ id: Int, at frame: AVAudioFramePosition, length: Int = 240) throws {
    try graph.schedule(
        id: id, sample: 1, at: AVAudioTime(sampleTime: frame, atRate: rate),
        duration: Double(length) / rate, gain: 1, pan: 0
    )
}

try schedule(2, at: 128)
try schedule(3, at: 128)
try schedule(4, at: 608, length: 60)
try schedule(5, at: 1024)
graph.stop(id: 5)

let output = AVAudioPCMBuffer(pcmFormat: stereo, frameCapacity: 2048)!
guard try graph.engine.renderOffline(2048, to: output) == .success,
      let samples = output.floatChannelData?[0] else {
    fatalError("macOS offline render failed")
}
let audible = (0..<Int(output.frameLength)).filter { abs(samples[$0]) > 0.01 }
guard let onset = audible.first,
      (126...130).contains(onset),
      audible.count == 300,
      audible[240] - onset == 480,
      samples[onset + 32] > 1.8 * samples[onset + 512],
      audible.last! < 1024 else {
    fatalError("Unexpected PCM starts, voice mix, cutoff or cancelled hit: \(String(describing: audible.first)), \(audible.count), \(String(describing: audible.last))")
}
print("PCM verified: simultaneous hits, exact 480-frame separation, choke at 60 frames, and cancellation.")
