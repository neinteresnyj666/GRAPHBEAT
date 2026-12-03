import Foundation
import JavaScriptCore

struct OstinatoGuitarProReader {
    let script: String

    func read(_ bytes: Data) throws -> String {
        guard let context = JSContext() else { throw ReadError("Could not start the Guitar Pro reader.") }
        context.evaluateScript(script)
        if let exception = context.exception {
            throw ReadError(exception.toString() ?? "Could not load the Guitar Pro reader.")
        }
        guard let result = context.objectForKeyedSubscript("readOstinatoGuitarPro")?
            .call(withArguments: [bytes.base64EncodedString()]), result.isString else {
            throw ReadError(context.exception?.toString() ?? "Could not read the Guitar Pro file.")
        }
        return result.toString()
    }

    struct ReadError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
}
