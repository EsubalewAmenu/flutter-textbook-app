import CommonCrypto
import Foundation

/// Matches MainActivity.prepareReaderFile on Android. Downloads are AES-wrapped
/// PDFs, not files that can be handed directly to the PDF viewer.
enum PdfFilePreparer {
  enum PreparationError: LocalizedError {
    case missingArguments, missingFile, invalidDocument, cryptography, fileIO

    var errorDescription: String? {
      switch self {
      case .missingArguments: return "Book path and filename are required."
      case .missingFile: return "Downloaded book file was not found."
      case .invalidDocument: return "Could not prepare this book. Please download it again."
      case .cryptography: return "Could not decrypt this book. Please download it again."
      case .fileIO: return "Could not read or write the book file."
      }
    }
  }

  static func prepare(
    sourcePath: String,
    originalFileName: String,
    cacheDirectory: URL? = nil
  ) throws -> String {
    guard !sourcePath.isEmpty,
      !originalFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw PreparationError.missingArguments }
    let fileManager = FileManager.default
    var isDirectory: ObjCBool = false
    guard fileManager.fileExists(atPath: sourcePath, isDirectory: &isDirectory),
      !isDirectory.boolValue
    else { throw PreparationError.missingFile }

    let caches: URL
    if let cacheDirectory = cacheDirectory {
      caches = cacheDirectory
    } else {
      caches = try fileManager.url(
        for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      )
    }
    let directory = caches.appendingPathComponent("reader_pdf", isDirectory: true)
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    // Unique paths prevent opening another book from overwriting an active reader.
    let destination = directory.appendingPathComponent("\(UUID().uuidString).pdf")
    var completed = false
    defer {
      if !completed { try? fileManager.removeItem(at: destination) }
    }

    let key = try deriveKey(originalFileName: originalFileName)
    let iv = [UInt8](repeating: 0, count: kCCBlockSizeAES128)
    var cryptor: CCCryptorRef?
    let createStatus = key.withUnsafeBytes { keyBytes in
      iv.withUnsafeBytes { ivBytes in
        CCCryptorCreate(
          CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
          keyBytes.baseAddress, kCCKeySizeAES256, ivBytes.baseAddress, &cryptor
        )
      }
    }
    guard createStatus == kCCSuccess, let cryptor = cryptor else {
      throw PreparationError.cryptography
    }
    defer { CCCryptorRelease(cryptor) }

    guard let input = InputStream(fileAtPath: sourcePath),
      let output = OutputStream(url: destination, append: false)
    else { throw PreparationError.fileIO }
    input.open()
    output.open()
    defer {
      input.close()
      output.close()
    }

    // Bound memory use even for large textbooks.
    let chunkSize = 64 * 1024
    let outputCapacity = chunkSize + kCCBlockSizeAES128
    var inputBuffer = [UInt8](repeating: 0, count: chunkSize)
    var outputBuffer = [UInt8](repeating: 0, count: outputCapacity)
    var totalBytes = 0
    while true {
      let count = input.read(&inputBuffer, maxLength: chunkSize)
      guard count >= 0 else { throw PreparationError.fileIO }
      if count == 0 { break }
      totalBytes += count
      var written = 0
      let status = inputBuffer.withUnsafeBytes { inputBytes in
        outputBuffer.withUnsafeMutableBytes { outputBytes in
          CCCryptorUpdate(
            cryptor, inputBytes.baseAddress, count,
            outputBytes.baseAddress, outputCapacity, &written
          )
        }
      }
      guard status == kCCSuccess else { throw PreparationError.cryptography }
      try write(outputBuffer, count: written, to: output)
    }
    guard totalBytes > 0, totalBytes % kCCBlockSizeAES128 == 0 else {
      throw PreparationError.invalidDocument
    }
    var finalCount = 0
    let finalStatus = outputBuffer.withUnsafeMutableBytes { outputBytes in
      CCCryptorFinal(cryptor, outputBytes.baseAddress, outputCapacity, &finalCount)
    }
    guard finalStatus == kCCSuccess else { throw PreparationError.cryptography }
    try write(outputBuffer, count: finalCount, to: output)
    output.close()

    let file = try FileHandle(forReadingFrom: destination)
    defer { file.closeFile() }
    guard file.readData(ofLength: 5) == Data("%PDF-".utf8) else {
      throw PreparationError.invalidDocument
    }
    completed = true
    return destination.path
  }

  private static func deriveKey(originalFileName: String) throws -> [UInt8] {
    // Android: PBKDF2WithHmacSHA1, 65,536 iterations, 256-bit key,
    // UTF-8 contentKey + original filename, and the same fixed 16-byte salt.
    let secret: [UInt8] = [118, 122, 102, 57, 43, 85, 51, 107, 97, 57, 60, 109, 49, 67, 60, 87]
    let password = secret + Array(originalFileName.utf8)
    let salt: [UInt8] = [69, 121, 101, 45, 62, 118, 101, 114, 69, 121, 101, 45, 62, 118, 101, 114]
    var key = [UInt8](repeating: 0, count: kCCKeySizeAES256)
    let status = password.withUnsafeBytes { passwordBytes in
      salt.withUnsafeBytes { saltBytes in
        key.withUnsafeMutableBytes { keyBytes in
          CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            passwordBytes.baseAddress!.assumingMemoryBound(to: Int8.self), password.count,
            saltBytes.baseAddress!.assumingMemoryBound(to: UInt8.self), salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 65_536,
            keyBytes.baseAddress!.assumingMemoryBound(to: UInt8.self), kCCKeySizeAES256
          )
        }
      }
    }
    guard status == kCCSuccess else { throw PreparationError.cryptography }
    return key
  }

  private static func write(_ bytes: [UInt8], count: Int, to output: OutputStream) throws {
    try bytes.withUnsafeBufferPointer { buffer in
      var offset = 0
      while offset < count {
        let written = output.write(buffer.baseAddress! + offset, maxLength: count - offset)
        guard written > 0 else { throw PreparationError.fileIO }
        offset += written
      }
    }
  }
}
