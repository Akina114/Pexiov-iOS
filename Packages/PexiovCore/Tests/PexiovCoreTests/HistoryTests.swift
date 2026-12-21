import Testing
@testable import PexiovCore

@Suite struct HistoryTests {

    @Test func novelProgressResolvesAndScalesOffset() {
        let lines = ["第一段", "第二段", "第三段"]
        let captured = NovelProgress.capture(lines: lines, index: 1, offset: 50, height: 100)
        #expect(captured != nil)
        #expect(captured!.resolve(lines: lines) == 1)
        // 前面插入一段仍能按指纹找回来
        #expect(captured!.resolve(lines: ["新增", "第一段", "第二段", "第三段"]) == 2)
        #expect(captured!.offsetFor(line: "第二段", newHeight: 200) == 100)
        #expect(captured!.offsetFor(line: "别的", newHeight: 200) == 0)
        #expect(NovelProgress.capture(lines: lines, index: 3, offset: 0, height: 10) == nil)
        #expect(NovelProgress.capture(lines: lines, index: 0, offset: 0, height: 0) == nil)
    }

    @Test func recordsOpenedSaveAndRoundTrip() {
        var entries: [HistoryEntry] = []
        let novel = HistoryEntry(id: "5", kind: .novel, title: "小说", cover: "c", ts: 100, authorId: 9, tags: ["a"])
        entries = HistoryRecords.opened(entries, entry: novel)
        let progress = NovelProgress(paragraph: 1, count: 3, fingerprint: 123, offset: 4, height: 10)!
        entries = HistoryRecords.save(entries, session: entries[0], progress: progress)
        #expect(entries[0].progress == progress)
        #expect(entries[0].ts == 100)

        let art = HistoryEntry(id: "7", kind: .artwork, title: "画", cover: "x", ts: 200)
        entries = HistoryRecords.opened(entries, entry: art)
        #expect(entries.map(\.kind) == [.artwork, .novel])

        let decoded = HistoryRecords.decode(HistoryRecords.encode(entries))
        #expect(decoded.count == 2)
        #expect(decoded.first?.kind == .artwork)
        #expect(decoded.last?.progress == progress)
        #expect(decoded.last?.authorId == 9)
        #expect(decoded.last?.tags == ["a"])
    }

    @Test func saveIgnoresStaleSession() {
        let entry = HistoryEntry(id: "5", kind: .novel, title: "t", cover: "", ts: 1)
        let entries = [entry]
        let stale = HistoryEntry(id: "5", kind: .novel, title: "t", cover: "", ts: 2)
        let progress = NovelProgress(paragraph: 0, count: 1, fingerprint: 1, offset: 0, height: 2)
        #expect(HistoryRecords.save(entries, session: stale, progress: progress) == entries)
    }

    @Test func decodeToleratesBrokenRows() {
        let raw = #"[{"id":"bad","kind":"novel","title":"x","cover":"","ts":1},{"id":"3","kind":"user","title":"作者","cover":"c","ts":2}]"#
        let decoded = HistoryRecords.decode(raw)
        #expect(decoded.count == 1)
        #expect(decoded.first?.kind == .user)
        #expect(decoded.first?.id == "3")
        #expect(HistoryRecords.decode("bad").isEmpty)
        #expect(HistoryRecords.decode(nil).isEmpty)
    }
}
