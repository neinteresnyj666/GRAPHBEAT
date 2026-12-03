import Foundation

let script = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let input = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
let reader = OstinatoGuitarProReader(script: script)

func trackCount(_ input: Data) throws -> Int {
    let score = try reader.read(input)
    let json = try JSONSerialization.jsonObject(with: Data(score.utf8)) as? [String: Any]
    return (json?["tracks"] as? [[String: Any]])?.count ?? 0
}

precondition(try! trackCount(input) == 1)
do {
    _ = try reader.read(Data("invalid Guitar Pro input".utf8))
    fatalError("Invalid input was accepted")
} catch {
    precondition(error.localizedDescription.contains("Unrecognized Guitar Pro file"))
}
precondition(try! trackCount(input) == 1)
print("Guitar Pro verified: valid GP3, invalid input, then valid GP3 again.")
