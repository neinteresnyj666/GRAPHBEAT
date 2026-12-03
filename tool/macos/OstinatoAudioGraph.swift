import AVFoundation
import Foundation

// Accessed on the platform thread. AVAudioEngine owns the real-time render thread.
final class OstinatoAudioGraph {
    let engine = AVAudioEngine()
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    private var buffers: [Int: AVAudioPCMBuffer] = [:]
    private var idle: [AVAudioPlayerNode] = []
    private var playing: [Int: AVAudioPlayerNode] = [:]

    static func schedulingDelay(first: Double, now: Double) -> Double {
        max(0, now + 0.025 - first)
    }

    init() {
        for _ in 0..<32 { idle.append(makePlayer()) }
    }

    func start() throws {
        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
    }

    private func makePlayer() -> AVAudioPlayerNode {
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        return player
    }

    func load(id: Int, pcm: Data, rate: Int) throws {
        let count = pcm.count / MemoryLayout<Float>.size
        guard rate == Int(format.sampleRate), count > 0,
              pcm.count == count * MemoryLayout<Float>.size,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let samples = buffer.floatChannelData?[0] else {
            throw AudioError.invalidSample(id)
        }
        buffer.frameLength = AVAudioFrameCount(count)
        let bytes = UnsafeMutableRawBufferPointer(start: samples, count: pcm.count)
        pcm.copyBytes(to: bytes)
        buffers[id] = buffer
    }

    func discard(id: Int) {
        buffers.removeValue(forKey: id)
    }

    func schedule(
        id: Int,
        sample: Int,
        at time: AVAudioTime?,
        duration: Double,
        gain: Float,
        pan: Float
    ) throws {
        guard let full = buffers[sample] else { throw AudioError.invalidSample(sample) }
        let exactFrames = duration * format.sampleRate
        guard exactFrames.isFinite, exactFrames >= 0.5 else { return }
        let frames = AVAudioFrameCount(min(Double(full.frameLength), exactFrames.rounded()))
        let buffer: AVAudioPCMBuffer
        if frames == full.frameLength {
            buffer = full
        } else {
            guard let cut = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
                  let from = full.floatChannelData?[0],
                  let to = cut.floatChannelData?[0] else { throw AudioError.invalidSample(sample) }
            cut.frameLength = frames
            to.update(from: from, count: Int(frames))
            buffer = cut
        }

        let player = idle.popLast() ?? makePlayer()
        playing[id] = player
        player.volume = gain
        player.pan = pan
        player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) {
            [weak self, weak player] _ in
            DispatchQueue.main.async {
                guard let self, let player, self.playing[id] === player else { return }
                self.stop(id: id)
            }
        }
        player.play(at: time)
    }

    func updateGain(id: Int, gain: Float) {
        playing[id]?.volume = gain
    }

    func stop(id: Int) {
        guard let player = playing.removeValue(forKey: id) else { return }
        player.stop()
        idle.append(player)
    }

    enum AudioError: LocalizedError {
        case invalidSample(Int)

        var errorDescription: String? {
            switch self {
            case .invalidSample(let id): return "Invalid or missing PCM sample \(id)."
            }
        }
    }
}
