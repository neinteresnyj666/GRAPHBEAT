import AVFoundation
import Darwin
import FlutterMacOS

final class OstinatoAudioBridge {
    private lazy var graph = OstinatoAudioGraph()

    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "ostinato/audio", binaryMessenger: messenger)
        channel.setMethodCallHandler { [self] call, result in
            do {
                switch call.method {
                case "start":
                    try graph.start()
                    result(nil)
                case "clock":
                    result([
                        "hostTime": AVAudioTime.seconds(forHostTime: mach_absolute_time()),
                        "latency": graph.engine.outputNode.presentationLatency,
                    ])
                case "commands":
                    guard let commands = call.arguments as? [[String: Any]] else {
                        throw CommandError.invalid
                    }
                    for command in commands { try apply(command) }
                    result(nil)
                default:
                    result(FlutterMethodNotImplemented)
                }
            } catch {
                result(FlutterError(code: "macos_audio", message: error.localizedDescription, details: nil))
            }
        }
    }

    private func apply(_ command: [String: Any]) throws {
        guard let op = command["op"] as? String, let id = command["id"] as? Int else {
            throw CommandError.invalid
        }
        switch op {
        case "load":
            guard let pcm = command["pcm"] as? FlutterStandardTypedData,
                  let rate = command["rate"] as? Int else { throw CommandError.invalid }
            try graph.load(id: id, pcm: pcm.data, rate: rate)
        case "discard":
            graph.discard(id: id)
        case "schedule":
            guard let sample = command["sample"] as? Int,
                  let when = command["when"] as? Double,
                  let duration = command["duration"] as? Double,
                  let gain = command["gain"] as? Double,
                  let pan = command["pan"] as? Double else { throw CommandError.invalid }
            let hostTime = AVAudioTime.hostTime(forSeconds: when)
            let time = hostTime > mach_absolute_time() ? AVAudioTime(hostTime: hostTime) : nil
            try graph.schedule(id: id, sample: sample, at: time, duration: duration, gain: Float(gain), pan: Float(pan))
        case "stop":
            graph.stop(id: id)
        case "gain":
            guard let gain = command["gain"] as? Double else { throw CommandError.invalid }
            graph.updateGain(id: id, gain: Float(gain))
        default:
            throw CommandError.invalid
        }
    }

    private enum CommandError: LocalizedError {
        case invalid

        var errorDescription: String? { "Invalid macOS audio command." }
    }
}
