import CoreFoundation
import Foundation
import zlib

public enum UgoiraError: Error, Equatable, Sendable, LocalizedError {
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .invalid(let reason): return reason
        }
    }
}

public struct UgoiraFrame: Codable, Hashable, Sendable {
    public var file: String
    public var delayMs: Int

    public init(file: String, delayMs: Int) {
        self.file = file
        self.delayMs = delayMs
    }
}

public struct UgoiraMetadata: Equatable, Sendable {
    public var zipUrl: String
    public var frames: [UgoiraFrame]

    private static let frameName = try! NSRegularExpression(
        pattern: "^[a-zA-Z0-9_-]{1,80}\\.(jpg|jpeg|png|webp)$",
        options: [.caseInsensitive]
    )

    public init(zipUrl: String, frames: [UgoiraFrame]) {
        self.zipUrl = zipUrl
        self.frames = frames
    }

    public static func parse(_ json: String) throws -> UgoiraMetadata {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraMetadataFormat)
        }
        if let error = root["error"] {
            if let flag = strictBool(error), flag {
                throw UgoiraError.invalid(L10n.ugoiraCouldnTRequestUgoiraMetadata)
            }
            if let flag = error as? String, flag.lowercased() == "true" {
                throw UgoiraError.invalid(L10n.ugoiraCouldnTRequestUgoiraMetadata)
            }
        }
        let body = (root["ugoira_metadata"] as? [String: Any]) ?? (root["body"] as? [String: Any])
        guard let body else { throw UgoiraError.invalid(L10n.ugoiraUgoiraMetadataMissing) }
        let zipSources: [Any?] = [
            (body["zip_urls"] as? [String: Any])?["medium"],
            body["src"],
            body["originalSrc"],
        ]
        var zipUrl: String?
        for raw in zipSources {
            guard let raw, !(raw is NSNull), let text = raw as? String else { continue }
            if let url = validZipURL(text) {
                zipUrl = url
                break
            }
        }
        guard let zipUrl else { throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraArchiveUrl) }
        guard let entries = body["frames"] as? [Any], (1...2000).contains(entries.count) else {
            throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraFrameList)
        }
        var frames: [UgoiraFrame] = []
        for entry in entries {
            guard let obj = entry as? [String: Any],
                  let file = obj["file"] as? String,
                  let delay = intValue(obj["delay"]), delay > 0 else {
                throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraFrameData)
            }
            let ns = file as NSString
            let full = NSRange(location: 0, length: ns.length)
            guard frameName.firstMatch(in: file, range: full)?.range == full else {
                throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraFrameFilename)
            }
            frames.append(UgoiraFrame(file: file, delayMs: delay))
        }
        return UgoiraMetadata(zipUrl: zipUrl, frames: frames)
    }

    private static func validZipURL(_ raw: String) -> String? {
        guard let comps = URLComponents(string: raw),
              comps.scheme == "https",
              comps.host == "i.pximg.net",
              comps.port == nil || comps.port == 443,
              comps.user == nil,
              comps.password == nil,
              comps.path.hasSuffix(".zip"),
              let url = comps.url else { return nil }
        return url.absoluteString
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func strictBool(_ value: Any) -> Bool? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}

/// 用累计截止时间定位帧；预解码、调度及渲染耗时都计入播放时间。
public struct UgoiraTimeline: Equatable, Sendable {
    private let ends: [Int64]
    public let durationMs: Int64

    public init(frames: [UgoiraFrame]) {
        var time: Int64 = 0
        var values: [Int64] = []
        for frame in frames {
            time += Int64(max(frame.delayMs, 1))
            values.append(time)
        }
        ends = values
        durationMs = time
    }

    private func wrapped(_ elapsedMs: Int64) -> Int64 {
        guard durationMs > 0 else { return 0 }
        let remainder = elapsedMs % durationMs
        return remainder >= 0 ? remainder : remainder + durationMs
    }

    public func indexAt(elapsedMs: Int64) -> Int {
        guard !ends.isEmpty, durationMs > 0 else { return 0 }
        let time = wrapped(elapsedMs)
        var low = 0
        var high = ends.count - 1
        while low < high {
            let mid = (low + high) / 2
            if ends[mid] > time {
                high = mid
            } else {
                low = mid + 1
            }
        }
        return low
    }

    public func remainingMs(elapsedMs: Int64) -> Int64 {
        guard !ends.isEmpty, durationMs > 0 else { return 1 }
        let time = wrapped(elapsedMs)
        return max(1, ends[indexAt(elapsedMs: elapsedMs)] - time)
    }
}

/// 先限制原始尺寸，再按 2 的幂采样。向上取整，避免奇数尺寸越界。
public func ugoiraSampleSize(width: Int, height: Int) throws -> Int {
    guard width >= 1, width <= 8192, height >= 1, height <= 8192,
          width * height <= 16_777_216 else {
        throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraDimensions)
    }
    var sample = 1
    while true {
        let w = (width + sample - 1) / sample
        let h = (height + sample - 1) / sample
        if max(w, h) <= 1600, w * h <= 1_572_864 {
            return sample
        }
        sample *= 2
    }
}

/// 解压后的动图帧集合（文件名仅用于匹配元数据，绝不参与路径拼接）。
public struct UgoiraArchive: Sendable {
    public let files: [String: Data]

    public init(files: [String: Data]) {
        self.files = files
    }

    public func data(for name: String) throws -> Data {
        guard let data = files[name] else {
            throw UgoiraError.invalid(L10n.ugoiraMissingUgoiraFrame(name))
        }
        return data
    }
}

public enum UgoiraZip {
    public static let zipLimit = 64 * 1024 * 1024
    public static let frameLimit = 8 * 1024 * 1024
    public static let expandedLimit = 96 * 1024 * 1024

    /// 只解析中央目录指向的帧，校验方法、大小、CRC 与文件名白名单。
    public static func unpack(
        zipData: Data,
        metadata: UgoiraMetadata,
        frameLimit: Int = frameLimit,
        expandedLimit: Int = expandedLimit
    ) throws -> UgoiraArchive {
        guard zipData.count <= zipLimit else {
            throw UgoiraError.invalid(L10n.ugoiraUgoiraArchiveTooLarge)
        }
        let bytes = [UInt8](zipData)
        guard bytes.count >= 22 else { throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraArchiveFormat) }
        let searchStart = max(0, bytes.count - 22 - 65535)
        var eocd = -1
        var index = bytes.count - 22
        while index >= searchStart {
            if u32(bytes, index) == 0x0605_4B50 {
                let commentLength = Int(u16(bytes, index + 20))
                if index + 22 + commentLength == bytes.count {
                    eocd = index
                    break
                }
            }
            index -= 1
        }
        guard eocd >= 0 else { throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraArchiveFormat) }
        let diskNumber = u16(bytes, eocd + 4)
        let startDisk = u16(bytes, eocd + 6)
        let entriesOnDisk = u16(bytes, eocd + 8)
        let totalEntries = u16(bytes, eocd + 10)
        let directorySize = Int(u32(bytes, eocd + 12))
        let directoryOffset = Int(u32(bytes, eocd + 16))
        guard diskNumber == 0, startDisk == 0, entriesOnDisk == totalEntries,
              directoryOffset >= 0, directorySize >= 0,
              directoryOffset + directorySize <= bytes.count else {
            throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraArchiveFormat)
        }
        var expected = Set(metadata.frames.map(\.file))
        var files: [String: Data] = [:]
        var totalExpanded = 0
        var offset = directoryOffset
        for _ in 0..<totalEntries {
            guard offset + 46 <= bytes.count, u32(bytes, offset) == 0x0201_4B50 else {
                throw UgoiraError.invalid(L10n.ugoiraCorruptedUgoiraArchiveDirectory)
            }
            let flags = u16(bytes, offset + 8)
            let method = u16(bytes, offset + 10)
            let crc = u32(bytes, offset + 16)
            let compressedSize = Int(u32(bytes, offset + 20))
            let uncompressedSize = Int(u32(bytes, offset + 24))
            let nameLength = Int(u16(bytes, offset + 28))
            let extraLength = Int(u16(bytes, offset + 30))
            let commentLength = Int(u16(bytes, offset + 32))
            let localOffset = Int(u32(bytes, offset + 42))
            let headerEnd = offset + 46 + nameLength + extraLength + commentLength
            guard headerEnd <= bytes.count else {
                throw UgoiraError.invalid(L10n.ugoiraCorruptedUgoiraArchiveDirectory)
            }
            let nameBytes = Array(bytes[(offset + 46)..<(offset + 46 + nameLength)])
            guard let name = String(bytes: nameBytes, encoding: .utf8), !name.isEmpty else {
                throw UgoiraError.invalid(L10n.ugoiraInvalidUgoiraFrameFilename)
            }
            if flags & 1 != 0 { throw UgoiraError.invalid(L10n.ugoiraUgoiraArchiveIsEncrypted) }
            let isDirectory = name.hasSuffix("/")
            guard !isDirectory, expected.remove(name) != nil else {
                throw UgoiraError.invalid(L10n.ugoiraUgoiraArchiveContainsAnUnknown)
            }
            guard method == 0 || method == 8 else {
                throw UgoiraError.invalid(L10n.ugoiraUnsupportedUgoiraCompressionMethod)
            }
            guard uncompressedSize > 0, uncompressedSize <= frameLimit,
                  uncompressedSize <= expandedLimit - totalExpanded else {
                throw UgoiraError.invalid(L10n.ugoiraUgoiraFrameTooLarge)
            }
            guard compressedSize >= 0, localOffset >= 0, localOffset + 30 <= bytes.count,
                  u32(bytes, localOffset) == 0x0403_4B50 else {
                throw UgoiraError.invalid(L10n.ugoiraCorruptedUgoiraArchiveEntry)
            }
            let localNameLength = Int(u16(bytes, localOffset + 26))
            let localExtraLength = Int(u16(bytes, localOffset + 28))
            let dataStart = localOffset + 30 + localNameLength + localExtraLength
            guard dataStart >= 0, dataStart <= bytes.count, compressedSize <= bytes.count - dataStart else {
                throw UgoiraError.invalid(L10n.ugoiraCorruptedUgoiraArchiveEntry)
            }
            let compressed = Data(bytes[dataStart..<(dataStart + compressedSize)])
            let data: Data
            if method == 0 {
                data = compressed
            } else {
                data = try inflateRaw(compressed, expectedSize: uncompressedSize)
            }
            guard data.count == uncompressedSize else {
                throw UgoiraError.invalid(L10n.ugoiraUgoiraFrameSizeMismatch)
            }
            let actualCRC = crcOf(data)
            guard actualCRC == crc else {
                throw UgoiraError.invalid(L10n.ugoiraUgoiraFrameChecksumFailed)
            }
            totalExpanded += data.count
            files[name] = data
            offset = headerEnd
        }
        guard expected.isEmpty else {
            throw UgoiraError.invalid(L10n.ugoiraUgoiraArchiveIsMissingFrames)
        }
        return UgoiraArchive(files: files)
    }

    private static func u16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        guard offset >= 0, offset + 2 <= bytes.count else { return 0 }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func u32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= bytes.count else { return 0 }
        return UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func crcOf(_ data: Data) -> UInt32 {
        data.withUnsafeBytes { raw in
            let pointer = raw.bindMemory(to: Bytef.self).baseAddress
            return UInt32(crc32(0, pointer, uInt(data.count)))
        }
    }

    private static func inflateRaw(_ compressed: Data, expectedSize: Int) throws -> Data {
        var stream = z_stream()
        let initResult = inflateInit2_(
            &stream,
            -MAX_WBITS,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initResult == Z_OK else {
            throw UgoiraError.invalid(L10n.ugoiraCouldnTExtractUgoiraArchive)
        }
        defer { inflateEnd(&stream) }
        var output = [UInt8](repeating: 0, count: expectedSize)
        let status: Int32 = compressed.withUnsafeBytes { inputRaw in
            output.withUnsafeMutableBytes { outputRaw in
                stream.next_in = UnsafeMutablePointer(mutating: inputRaw.bindMemory(to: Bytef.self).baseAddress)
                stream.avail_in = uInt(compressed.count)
                stream.next_out = outputRaw.bindMemory(to: Bytef.self).baseAddress
                stream.avail_out = uInt(expectedSize)
                let result = inflate(&stream, Z_FINISH)
                if result == Z_STREAM_END, Int(stream.total_out) == expectedSize {
                    return Z_OK
                }
                return result == Z_STREAM_END ? -1 : result
            }
        }
        guard status == Z_OK else {
            throw UgoiraError.invalid(L10n.ugoiraCouldnTExtractUgoiraArchive)
        }
        return Data(output)
    }
}
