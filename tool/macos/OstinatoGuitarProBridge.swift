import Cocoa
import FlutterMacOS

final class OstinatoGuitarProBridge {
    private let queue = DispatchQueue(label: "ostinato.guitar-pro", qos: .userInitiated, attributes: .concurrent)
    private lazy var reader = NSDataAsset(name: "GuitarProReader")
        .flatMap { String(data: $0.data, encoding: .utf8) }
        .map(OstinatoGuitarProReader.init(script:))

    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "ostinato/guitar-pro", binaryMessenger: messenger)
        channel.setMethodCallHandler { [self] call, result in
            guard call.method == "read" else { return result(FlutterMethodNotImplemented) }
            guard let input = call.arguments as? FlutterStandardTypedData,
                  input.data.count <= 20 * 1024 * 1024,
                  let reader else {
                return result(FlutterError(code: "guitar_pro", message: "Guitar Pro reader is unavailable or the file is too large.", details: nil))
            }
            let bytes = input.data
            queue.async {
                let response: Any
                do {
                    response = try reader.read(bytes)
                } catch {
                    response = FlutterError(code: "guitar_pro", message: error.localizedDescription, details: nil)
                }
                DispatchQueue.main.async { result(response) }
            }
        }
    }
}
