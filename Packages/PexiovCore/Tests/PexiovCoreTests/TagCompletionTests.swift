import Testing
@testable import PexiovCore

@Suite struct TagCompletionTests {

    @Test func lastWordHandlesHashAndPrefixes() {
        #expect(TagCompletion.lastWord("猫") == "猫")
        #expect(TagCompletion.lastWord("#初音") == "初音")
        #expect(TagCompletion.lastWord("猫 #初音") == "初音")
        #expect(TagCompletion.lastWord("猫 -初音") == "初音")
        #expect(TagCompletion.lastWord("123456") == "")
        #expect(TagCompletion.lastWord("猫 ") == "")
        #expect(TagCompletion.lastWord(String(repeating: "a", count: 101)) == "")
    }

    @Test func replaceLastTagKeepsExistingHash() {
        #expect(TagCompletion.replaceLastTag("猫 #初", name: "初音ミク") == "猫 #初音ミク")
        #expect(TagCompletion.replaceLastTag("猫 初", name: "初音ミク") == "猫 #初音ミク")
        #expect(TagCompletion.replaceLastTag("#初", name: "初音ミク") == "#初音ミク")
        #expect(TagCompletion.replaceLast("猫 初", name: "初音") == "猫 初音")
    }

    @Test func parsesRemoteTagsAndDropsSameTranslation() {
        let body = #"{"tags":[{"name":"初音ミク","translated_name":"初音未来"},{"name":"初音ミク","translated_name":"重复"},{"name":"vocaloid","translated_name":"vocaloid"},{"name":"  ","translated_name":"空"}]}"#
        let parsed = TagCompletion.parse(body)
        #expect(parsed == [
            SuggestedTag(name: "初音ミク", translation: "初音未来"),
            SuggestedTag(name: "vocaloid", translation: ""),
        ])
        #expect(TagCompletion.parse("{}").isEmpty)
    }

    @Test func localMatchesContainingCaseInsensitive() {
        let local = TagCompletion.local("miku", names: ["Hatsune Miku", "miku", "Miku", "其他"])
        #expect(local.map(\.name) == ["Hatsune Miku", "miku"])
    }
}
