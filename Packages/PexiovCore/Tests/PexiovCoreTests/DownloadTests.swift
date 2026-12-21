import Foundation
import Testing
@testable import PexiovCore

@Suite struct DownloadTests {

    @Test func saveFileNameCleansAndTruncates() {
        #expect(SaveFileName.base(title: "标题", userName: "画师", id: 123, page: 0) == "画师 - 标题 - 123_p0")
        #expect(SaveFileName.base(title: "a/b:c*?", userName: "  name  ", id: 0, page: 2)
            == "name - a_b_c__ - p2")
        #expect(SaveFileName.base(title: "标题", userName: "画师", id: 123, page: 4, renamed: false) == "pixiv_123_p4")
        #expect(SaveFileName.base(title: "", userName: "", id: 0, page: 0, renamed: false) == "pixiv_p0")
        let long = String(repeating: "长", count: 80)
        #expect(SaveFileName.base(title: long, userName: "", id: 1, page: 0).hasPrefix(String(repeating: "长", count: 48)))
        #expect(SaveFileName.typeFolder(1) == "漫画")
        #expect(SaveFileName.typeFolder(2) == "动图")
        #expect(SaveFileName.typeFolder(0) == "插画")
        #expect(SaveFileName.imageSubDir(type: 1, byType: true) == "漫画")
        #expect(SaveFileName.imageSubDir(type: 1, byType: false) == "")
    }

    @Test func stateEnqueueRetryClearReplace() {
        let a = DownloadPage(id: 1, index: 0, title: "t", url: "https://i.pximg.net/a.jpg", base: "b0", dir: "插画")
        let b = DownloadPage(id: 1, index: 1, title: "t", url: "https://i.pximg.net/b.jpg", base: "b1", dir: "插画")
        let invalid = DownloadPage(id: 2, index: -1, title: "t", url: "https://x", base: "b", dir: "")
        let blankUrl = DownloadPage(id: 2, index: 0, title: "t", url: "  ", base: "b", dir: "")
        var state = DownloadState().enqueue([a, b, invalid, blankUrl, a])
        #expect(state.pages.map(\.key) == ["1_p0", "1_p1"])
        #expect(state.enqueue([a]).pages.count == 2)

        let failed = DownloadPage(
            id: 1, index: 1, title: "t", url: b.url, base: b.base, dir: b.dir, failure: "网络错误"
        )
        state = state.replace(failed)
        #expect(state.pages[1].failure == "网络错误")
        #expect(!state.pages[1].waiting)
        #expect(state.retry("1_p0").pages[1].failure == "网络错误")
        state = state.retry()
        #expect(state.pages[1].failure == nil)
        #expect(state.pages[1].waiting)

        let saved = DownloadPage(id: 1, index: 0, title: "t", url: a.url, base: a.base, dir: a.dir, saved: true)
        state = state.replace(saved)
        #expect(state.pages[0].saved)
        #expect(state.clearCompleted().pages.map(\.key) == ["1_p1"])

        let paused = DownloadState(pages: state.pages, paused: true).enqueue([b])
        #expect(paused.paused)
        #expect(paused.pages.count == 2)
    }

    @Test func storeRoundTripAndInvalid() throws {
        let state = DownloadState(
            pages: [
                DownloadPage(id: 10, index: 0, title: "标题", url: "https://i.pximg.net/a.jpg", base: "b", dir: "漫画", saved: true),
                DownloadPage(id: 10, index: 1, title: "标题", url: "https://i.pximg.net/b.jpg", base: "b1", dir: "漫画", failure: "连接超时", pendingUri: "tok"),
            ],
            paused: true
        )
        let raw = DownloadStoreCodec.encode(state)
        let decoded = try DownloadStoreCodec.decode(raw)
        #expect(decoded == state)

        #expect(throws: DownloadStoreError.self) { _ = try DownloadStoreCodec.decode("not json") }
        #expect(throws: DownloadStoreError.self) { _ = try DownloadStoreCodec.decode(#"{"version":2,"paused":false,"pages":[]}"#) }
        #expect(throws: DownloadStoreError.self) { _ = try DownloadStoreCodec.decode(#"{"version":1,"paused":"no","pages":[]}"#) }
        #expect(throws: DownloadStoreError.self) {
            _ = try DownloadStoreCodec.decode(#"{"version":1,"paused":false,"pages":[{"id":1,"index":0,"title":"t","url":"u","base":"b","dir":"","saved":"maybe"}]}"#)
        }
    }
}
