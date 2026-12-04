import Foundation

@main
struct PdfFilePreparerTests {
  static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
  }

  static func main() throws {
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let cache = root.appendingPathComponent("cache")
    let fileManager = FileManager.default
    for index in 0..<3 {
      let source = root.appendingPathComponent("\(index).encrypted")
      let name = try String(contentsOf: root.appendingPathComponent("\(index).name"), encoding: .utf8)
      let original = try Data(contentsOf: source)
      let expected = try Data(contentsOf: root.appendingPathComponent("\(index).plain"))
      let result = try PdfFilePreparer.prepare(
        sourcePath: source.path, originalFileName: name, cacheDirectory: cache
      )
      let actual = try Data(contentsOf: URL(fileURLWithPath: result))
      let preservedSource = try Data(contentsOf: source)
      require(actual == expected, "iOS must decrypt Android-compatible bytes exactly")
      require(preservedSource == original, "Downloaded originals must remain unchanged")
      let second = try PdfFilePreparer.prepare(
        sourcePath: source.path, originalFileName: name, cacheDirectory: cache
      )
      require(second != result, "Opening a second reader must not overwrite an active file")
      let firstAgain = try Data(contentsOf: URL(fileURLWithPath: result))
      require(firstAgain == expected, "Previously opened books must remain readable")
      print("PASS: Android-compatible decryption fixture \(index) (\(expected.count) bytes)")
    }

    func expectFailure(_ path: String, _ name: String) throws {
      let directory = cache.appendingPathComponent("reader_pdf")
      let before = Set(try fileManager.contentsOfDirectory(atPath: directory.path))
      var rejected = false
      do {
        _ = try PdfFilePreparer.prepare(
          sourcePath: path, originalFileName: name, cacheDirectory: cache
        )
      } catch { rejected = true }
      require(rejected, "Invalid input must be rejected: \(path), filename \(name)")
      let after = Set(try fileManager.contentsOfDirectory(atPath: directory.path))
      require(before == after, "Failed preparations must remove partial decrypted files")
    }
    try expectFailure(root.appendingPathComponent("0.encrypted").path, "Wrong filename.pdf")
    try expectFailure(root.appendingPathComponent("missing.encrypted").path, "Grade 1.pdf")
    try expectFailure(root.appendingPathComponent("0.encrypted").path, "")
    try expectFailure(root.appendingPathComponent("3.encrypted").path, "invalid.pdf")
    let original = try Data(contentsOf: root.appendingPathComponent("0.encrypted"))
    let truncated = root.appendingPathComponent("truncated.encrypted")
    try original.dropLast().write(to: truncated)
    try expectFailure(truncated.path, "Grade 1.pdf")
    let empty = root.appendingPathComponent("empty.encrypted")
    try Data().write(to: empty)
    try expectFailure(empty.path, "Grade 1.pdf")
    print("PASS: wrong key, missing file/filename, non-PDF, truncated and empty downloads")
    print("PASS: failed preparations leave no decrypted cache files")
  }
}
