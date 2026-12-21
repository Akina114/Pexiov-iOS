import Testing
@testable import PexiovCore

@Suite struct MuteRulesTests {

    @Test func hidesUserTagWorkAndNovel() {
        var rules = MuteRules()
        let user = MuteEntry.user(id: 42, name: "artist")!
        rules = rules.update(user, muted: true)
        #expect(rules.hiddenUser(42))
        #expect(rules.hidden(id: 1, userId: 42, tags: []))

        let tag = MuteEntry.tag(name: " R-18 ")!
        rules = rules.update(tag, muted: true)
        #expect(tag.value == "r-18")
        #expect(rules.hiddenTag("R-18"))
        #expect(rules.hidden(id: 2, userId: 0, tags: ["other", "r-18"]))

        let work = MuteEntry.work(id: 7, title: "title")!
        rules = rules.update(work, muted: true)
        #expect(rules.hidden(id: 7, userId: 0, tags: []))
        #expect(!rules.hidden(id: 7, userId: 0, tags: [], novel: true))

        let novel = MuteEntry.novel(id: 7, title: "novel")!
        rules = rules.update(novel, muted: true)
        #expect(rules.hidden(id: 7, userId: 0, tags: [], novel: true))

        rules = rules.update(work, muted: false)
        #expect(!rules.hidden(id: 7, userId: 0, tags: []))
    }

    @Test func encodeDecodeRoundTrip() {
        var rules = MuteRules()
        rules = rules.update(MuteEntry.user(id: 9, name: "u")!, muted: true)
        rules = rules.update(MuteEntry.tag(name: "猫")!, muted: true)
        rules = rules.update(MuteEntry.work(id: 12, title: "w")!, muted: true)
        let json = rules.encode()
        let decoded = MuteRules.decode(json)
        #expect(decoded.entries == rules.entries)
        #expect(decoded.hiddenUser(9))
        #expect(decoded.hiddenTag("猫"))
        #expect(decoded.hidden(id: 12, userId: 0, tags: []))
        #expect(MuteRules.decode(nil).entries.isEmpty)
        #expect(MuteRules.decode("bad json").entries.isEmpty)
    }

    @Test func invalidEntriesRejected() {
        #expect(MuteEntry.user(id: 0, name: "x") == nil)
        #expect(MuteEntry.work(id: -1, title: "x") == nil)
        #expect(MuteEntry.tag(name: "   ") == nil)
    }
}
