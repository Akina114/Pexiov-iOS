import Foundation
import Testing
@testable import PexiovCore

@Suite struct TagCoverCacheTests {

    @Test func peekReturnsEntryWithinTtl() {
        let cache = TagCoverCache()
        let t0 = Date(timeIntervalSince1970: 1_000)
        cache.put("猫", url: "https://i.pximg.net/cover.jpg", now: t0)
        #expect(cache.peek("猫", now: t0) == "https://i.pximg.net/cover.jpg")
        #expect(cache.peek("猫", now: t0.addingTimeInterval(TagCoverCache.ttl)) == "https://i.pximg.net/cover.jpg")
        #expect(cache.peek("猫", now: t0.addingTimeInterval(TagCoverCache.ttl + 1)) == nil)
        #expect(cache.peek("犬", now: t0) == nil)
    }

    @Test func emptyUrlsAreNotCachedAndPutRefreshesTimestamp() {
        let cache = TagCoverCache()
        let t0 = Date(timeIntervalSince1970: 1_000)
        cache.put("猫", url: "", now: t0)
        #expect(cache.peek("猫", now: t0) == nil)
        cache.put("猫", url: "https://i.pximg.net/a.jpg", now: t0)
        let t1 = t0.addingTimeInterval(300)
        cache.put("猫", url: "https://i.pximg.net/b.jpg", now: t1)
        #expect(cache.peek("猫", now: t0.addingTimeInterval(TagCoverCache.ttl + 1)) == "https://i.pximg.net/b.jpg")
    }

    @Test func clearRemovesAllEntries() {
        let cache = TagCoverCache()
        cache.put("猫", url: "https://i.pximg.net/a.jpg")
        cache.clear()
        #expect(cache.peek("猫") == nil)
    }
}
