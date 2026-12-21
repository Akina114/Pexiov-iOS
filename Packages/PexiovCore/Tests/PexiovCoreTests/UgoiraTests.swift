import Foundation
import Testing
import zlib
@testable import PexiovCore

@Suite struct UgoiraTests {

    @Test func metadataParseAppAndWeb() throws {
        let app = """
        {"illust_id":1,"ugoira_metadata":{"zip_urls":{"medium":"https://i.pximg.net/img-zip-ugoira/img/2026/01/01/1_ugoira1920x1080.zip"},
         "frames":[{"file":"000000.jpg","delay":100},{"file":"000001.png","delay":"40"}]}}
        """
        let meta = try UgoiraMetadata.parse(app)
        #expect(meta.zipUrl == "https://i.pximg.net/img-zip-ugoira/img/2026/01/01/1_ugoira1920x1080.zip")
        #expect(meta.frames == [UgoiraFrame(file: "000000.jpg", delayMs: 100), UgoiraFrame(file: "000001.png", delayMs: 40)])

        let web = """
        {"error":false,"body":{"src":"https://i.pximg.net/a/fallback.zip",
         "frames":[{"file":"000000.webp","delay":33}]}}
        """
        let webMeta = try UgoiraMetadata.parse(web)
        #expect(webMeta.zipUrl == "https://i.pximg.net/a/fallback.zip")
        #expect(webMeta.frames.count == 1)

        // 非法 zip / 文件名 / 帧数 / delay 都要拒绝
        let bad = [
            #"{"error":true}"#,
            #"{"body":{"src":"http://i.pximg.net/a.zip","frames":[{"file":"a.jpg","delay":1}]}}"#,
            #"{"body":{"src":"https://evil.example/a.zip","frames":[{"file":"a.jpg","delay":1}]}}"#,
            #"{"body":{"src":"https://i.pximg.net/a.jpg","frames":[{"file":"a.jpg","delay":1}]}}"#,
            #"{"body":{"src":"https://i.pximg.net/a.zip","frames":[]}}"#,
            #"{"body":{"src":"https://i.pximg.net/a.zip","frames":[{"file":"../a.jpg","delay":1}]}}"#,
            #"{"body":{"src":"https://i.pximg.net/a.zip","frames":[{"file":"a.jpg","delay":0}]}}"#,
            #"{"body":{"src":"https://i.pximg.net/a.zip","frames":[{"file":"a.jpg"}]}}"#,
            "not json",
        ]
        for body in bad {
            #expect(throws: UgoiraError.self) {
                _ = try UgoiraMetadata.parse(body)
            }
        }
    }

    @Test func timelineAndSampleSize() throws {
        let timeline = UgoiraTimeline(frames: [
            UgoiraFrame(file: "a", delayMs: 100),
            UgoiraFrame(file: "b", delayMs: 200),
        ])
        #expect(timeline.durationMs == 300)
        #expect(timeline.indexAt(elapsedMs: 0) == 0)
        #expect(timeline.indexAt(elapsedMs: 99) == 0)
        #expect(timeline.indexAt(elapsedMs: 100) == 1)
        #expect(timeline.indexAt(elapsedMs: 299) == 1)
        #expect(timeline.indexAt(elapsedMs: 300) == 0)
        #expect(timeline.indexAt(elapsedMs: -1) == 1)
        #expect(timeline.remainingMs(elapsedMs: 50) == 50)
        #expect(timeline.remainingMs(elapsedMs: 100) == 200)

        #expect(try ugoiraSampleSize(width: 1000, height: 1000) == 1)
        #expect(try ugoiraSampleSize(width: 3200, height: 3200) == 4)
        #expect(try ugoiraSampleSize(width: 3001, height: 3000) == 4)
        #expect(throws: UgoiraError.self) { _ = try ugoiraSampleSize(width: 0, height: 10) }
        #expect(throws: UgoiraError.self) { _ = try ugoiraSampleSize(width: 9000, height: 10) }
        #expect(throws: UgoiraError.self) { _ = try ugoiraSampleSize(width: 5000, height: 5000) }
    }

    @Test func zipUnpackStoredAndDeflate() throws {
        let frameA = Data("frame-a-content".utf8)
        let frameB = Data(repeating: 0xAB, count: 4096)
        let zip = makeZip(entries: [
            ("000000.jpg", frameA, false),
            ("000001.png", frameB, true),
        ])
        let metadata = UgoiraMetadata(zipUrl: "https://i.pximg.net/a.zip", frames: [
            UgoiraFrame(file: "000000.jpg", delayMs: 50),
            UgoiraFrame(file: "000001.png", delayMs: 60),
        ])
        let archive = try UgoiraZip.unpack(zipData: zip, metadata: metadata)
        #expect(try archive.data(for: "000000.jpg") == frameA)
        #expect(try archive.data(for: "000001.png") == frameB)

        // 缺帧
        let missing = UgoiraMetadata(zipUrl: metadata.zipUrl, frames: metadata.frames + [UgoiraFrame(file: "000002.jpg", delayMs: 10)])
        #expect(throws: UgoiraError.self) { _ = try UgoiraZip.unpack(zipData: zip, metadata: missing) }
        // 未知文件
        let unknownZip = makeZip(entries: [("000000.jpg", frameA, false), ("extra.jpg", Data([1]), false)])
        let onlyA = UgoiraMetadata(zipUrl: metadata.zipUrl, frames: [UgoiraFrame(file: "000000.jpg", delayMs: 50)])
        #expect(throws: UgoiraError.self) { _ = try UgoiraZip.unpack(zipData: unknownZip, metadata: onlyA) }
        // 帧大小限制
        #expect(throws: UgoiraError.self) {
            _ = try UgoiraZip.unpack(zipData: zip, metadata: metadata, frameLimit: 100)
        }
        // 损坏的中央目录 / 截断
        #expect(throws: UgoiraError.self) {
            _ = try UgoiraZip.unpack(zipData: Data(zip.prefix(zip.count - 5)), metadata: metadata)
        }
        #expect(throws: UgoiraError.self) {
            _ = try UgoiraZip.unpack(zipData: Data("not a zip".utf8), metadata: onlyA)
        }
    }

    // MARK: - ZIP 构造测试工具

    private func makeZip(entries: [(name: String, data: Data, deflate: Bool)]) -> Data {
        var output = Data()
        var central = Data()
        for entry in entries {
            let name = Data(entry.name.utf8)
            let stored = entry.deflate ? rawDeflate(entry.data) : entry.data
            let method: UInt16 = entry.deflate ? 8 : 0
            let crc = crc32Value(entry.data)
            let localOffset = UInt32(output.count)

            output.appendLE32(0x0403_4B50)
            output.appendLE16(20)
            output.appendLE16(0)
            output.appendLE16(method)
            output.appendLE16(0)
            output.appendLE16(0)
            output.appendLE32(crc)
            output.appendLE32(UInt32(stored.count))
            output.appendLE32(UInt32(entry.data.count))
            output.appendLE16(UInt16(name.count))
            output.appendLE16(0)
            output.append(name)
            output.append(stored)

            central.appendLE32(0x0201_4B50)
            central.appendLE16(20)
            central.appendLE16(20)
            central.appendLE16(0)
            central.appendLE16(method)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE32(crc)
            central.appendLE32(UInt32(stored.count))
            central.appendLE32(UInt32(entry.data.count))
            central.appendLE16(UInt16(name.count))
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE16(0)
            central.appendLE32(0)
            central.appendLE32(localOffset)
            central.append(name)
        }
        let centralOffset = UInt32(output.count)
        output.append(central)
        output.appendLE32(0x0605_4B50)
        output.appendLE16(0)
        output.appendLE16(0)
        output.appendLE16(UInt16(entries.count))
        output.appendLE16(UInt16(entries.count))
        output.appendLE32(UInt32(central.count))
        output.appendLE32(centralOffset)
        output.appendLE16(0)
        return output
    }

    private func crc32Value(_ data: Data) -> UInt32 {
        data.withUnsafeBytes { raw in
            UInt32(crc32(0, raw.bindMemory(to: Bytef.self).baseAddress, uInt(data.count)))
        }
    }

    private func rawDeflate(_ data: Data) -> Data {
        var stream = z_stream()
        let initResult = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            -MAX_WBITS,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        precondition(initResult == Z_OK)
        defer { deflateEnd(&stream) }
        let bound = Int(deflateBound(&stream, uLong(data.count)))
        var output = [UInt8](repeating: 0, count: max(bound, 16))
        let outputCount = output.count
        let status: Int32 = data.withUnsafeBytes { inputRaw in
            output.withUnsafeMutableBytes { outputRaw in
                stream.next_in = UnsafeMutablePointer(mutating: inputRaw.bindMemory(to: Bytef.self).baseAddress)
                stream.avail_in = uInt(data.count)
                stream.next_out = outputRaw.bindMemory(to: Bytef.self).baseAddress
                stream.avail_out = uInt(outputCount)
                return deflate(&stream, Z_FINISH)
            }
        }
        precondition(status == Z_STREAM_END)
        return Data(output.prefix(Int(stream.total_out)))
    }
}

private extension Data {
    mutating func appendLE16(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendLE32(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
