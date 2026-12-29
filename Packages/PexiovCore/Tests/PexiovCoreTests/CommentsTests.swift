import Foundation
import Testing
@testable import PexiovCore

@Suite struct CommentParsersTests {

    @Test func stampURLValidatesAndEncodesIdentifier() {
        #expect(CommentParsers.stampURL("123") == "https://s.pximg.net/common/images/stamp/generated-stamps/123_s.jpg")
        #expect(CommentParsers.stampURL("abc_1-2") == "https://s.pximg.net/common/images/stamp/generated-stamps/abc_1-2_s.jpg")
        #expect(CommentParsers.stampURL("  123  ") == "https://s.pximg.net/common/images/stamp/generated-stamps/123_s.jpg")
        #expect(CommentParsers.stampURL("") == nil)
        #expect(CommentParsers.stampURL("   ") == nil)
        #expect(CommentParsers.stampURL("123/../../evil") == nil)
        #expect(CommentParsers.stampURL("猫") == nil)
        #expect(CommentParsers.stampURL("123?x=1") == nil)
    }

    @Test func parseCommentsTrimsUserNameAndHandlesFallbacks() throws {
        let json = """
        {"body":{"comments":[
          {"id":"1","userName":"  Alice  ","userId":"77","comment":"hi","commentDate":"2026-01-01T00:00:00+09:00","editable":true,"hasReplies":true},
          {"id":"2","userName":"   ","userId":"78","isDeletedUser":true,"comment":"x","editable":false},
          {"id":"3","userName":null,"isDeletedUser":false,"comment":"y"},
          {"id":"0","userName":"invalid id"}
        ],"hasNext":true}}
        """
        let page = try #require(CommentParsers.parseComments(json))
        #expect(page.items.count == 3)
        #expect(page.items[0].userName == "Alice")
        #expect(page.items[0].displayName == "Alice")
        #expect(page.items[0].editable)
        #expect(page.items[0].hasReplies)
        #expect(page.items[1].userName == "")
        #expect(page.items[1].isDeletedUser)
        #expect(page.items[1].displayName == L10n.commentDeactivatedUser)
        #expect(!page.items[1].editable)
        #expect(page.items[2].userName == "")
        #expect(!page.items[2].isDeletedUser)
        #expect(page.items[2].displayName == L10n.commentAnonymousUser)
        #expect(page.hasNext)
    }

    @Test func cachedWorkCommentDisplayNameUpdatesAcrossLanguages() throws {
        let json = """
        {"body":{"comments":[
          {"id":"1","userName":"Alice","userId":"77","comment":"hi"},
          {"id":"2","userName":"","userId":"78","isDeletedUser":true,"comment":"x"},
          {"id":"3","userName":null,"isDeletedUser":false,"comment":"y"}
        ]}}
        """
        let page = try #require(CommentParsers.parseComments(json))
        let named = page.items[0]
        let deleted = page.items[1]
        let anonymous = page.items[2]

        for lang in ResolvedLanguage.allCases {
            #expect(named.displayName(language: lang) == "Alice")
        }
        #expect(deleted.displayName(language: .zhHans) == I18n.translate("comment.deactivated_user", resolved: .zhHans))
        #expect(deleted.displayName(language: .en) == I18n.translate("comment.deactivated_user", resolved: .en))
        #expect(deleted.displayName(language: .ja) == I18n.translate("comment.deactivated_user", resolved: .ja))
        #expect(deleted.displayName(language: .zhHans) != deleted.displayName(language: .en))

        #expect(anonymous.displayName(language: .zhHans) == I18n.translate("comment.anonymous_user", resolved: .zhHans))
        #expect(anonymous.displayName(language: .en) == I18n.translate("comment.anonymous_user", resolved: .en))
        #expect(anonymous.displayName(language: .ja) == I18n.translate("comment.anonymous_user", resolved: .ja))
        #expect(anonymous.displayName(language: .zhHans) != anonymous.displayName(language: .en))
    }

    @Test func parseCommentsRejectsMalformedAndErrorPayloads() {
        #expect(CommentParsers.parseComments("not json") == nil)
        #expect(CommentParsers.parseComments("{}") == nil)
        #expect(CommentParsers.parseComments(#"{"error":true,"body":{"comments":[]}}"#) == nil)
        #expect(CommentParsers.parseComments(#"{"body":{"comments":null}}"#) == nil)
    }

    @Test func parseStampsTrimsAndDropsNonStringOrBlankIds() throws {
        let json = """
        {"body":{"user_status":{"stamp_series":[
          {"slug":"set1","name":"Set 1","stamps":["  101  ", "", "   ", 102, true, null]},
          {"slug":"empty","name":"Empty","stamps":["   "]}
        ]}}}
        """
        let series = CommentParsers.parseStamps(json)
        #expect(series.count == 1)
        #expect(series[0].slug == "set1")
        #expect(series[0].stamps == ["101", "102"])
    }

    @Test func parseStampsHandlesMalformedPayloads() {
        #expect(CommentParsers.parseStamps("not json").isEmpty)
        #expect(CommentParsers.parseStamps("{}").isEmpty)
        #expect(CommentParsers.parseStamps(#"{"body":{"user_status":null}}"#).isEmpty)
    }
}
