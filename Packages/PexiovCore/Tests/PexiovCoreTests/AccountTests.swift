import Foundation
import Testing
@testable import PexiovCore

@Suite struct AccountTests {

    @Test func authTokenParsesAccountFields() throws {
        let body = """
        {"response":{"access_token":"at","refresh_token":"rt","expires_in":7200,
         "user":{"name":"主人","id":"12345","is_premium":true,"account":"@artist",
          "mail_address":"me@example.com","is_mail_authorized":true,"x_restrict":"2",
          "profile_image_urls":{"px_170x170":"https://i.pximg.net/avatar.jpg"}}}}
        """
        let token = try AuthCore.parseTokenResponse(Data(body.utf8))
        #expect(token.userName == "主人")
        #expect(token.userId == 12345)
        #expect(token.isPremium)
        #expect(token.expiresIn == 7200)
        #expect(token.account == "artist")
        #expect(token.email == "me@example.com")
        #expect(token.verified == true)
        #expect(token.rating == 2)
        #expect(token.avatarUrl == "https://i.pximg.net/avatar.jpg")
    }

    @Test func accountInfoReadWithFallbacks() {
        let first = AccountInfo.read(
            user: [
                "account": "@handle",
                "mail_address": "a@b.com",
                "is_email_verified": "0",
                "x_restrict": 1,
                "is_premium": false,
            ],
            expiresAt: 100,
            method: "web"
        )
        #expect(first.handle == "handle")
        #expect(first.email == "a@b.com")
        #expect(first.maskedEmail == "••••••••@b.com")
        #expect(first.verified == false)
        #expect(first.rating == 1)
        #expect(first.premium == false)
        #expect(first.expiresAt == 100)
        #expect(first.method == "web")

        // 同一邮箱缺字段时沿用旧状态
        let second = AccountInfo.read(
            user: ["is_premium": true, "name": "n"],
            expiresAt: 200,
            method: "web",
            previous: first
        )
        #expect(second.handle == "handle")
        #expect(second.email == "a@b.com")
        #expect(second.verified == false)
        #expect(second.rating == 1)
        #expect(second.premium == true)
        #expect(second.expiresAt == 200)

        // 换邮箱后旧验证状态不沿用；x_restrict 显式为非法值时不回退
        let third = AccountInfo.read(
            user: ["email": "new@x.org", "x_restrict": 9],
            expiresAt: 300,
            method: "token",
            previous: first
        )
        #expect(third.email == "new@x.org")
        #expect(third.verified == nil)
        #expect(third.rating == nil)
        #expect(third.maskedEmail == "••••••••@x.org")
        #expect(AccountInfo().maskedEmail == "")
    }

    @Test func parseMyProfileFieldsAndFallback() throws {
        let body = """
        {"body":{"user":{"id":"55","name":"画师甲","comment":"你好","profile_image_urls":{"px_170x170":"https://i.pximg.net/a.jpg"}},
         "profile":{"total_illusts":12,"total_follow_users":"34"}}}
        """
        let profile = try #require(PixivParsers.parseMyProfile(body, fallbackUserId: 1, fallbackName: "fallback"))
        #expect(profile.userId == 55)
        #expect(profile.name == "画师甲")
        #expect(profile.avatarUrl == "https://i.pximg.net/a.jpg")
        #expect(profile.comment == "你好")
        #expect(profile.totalIllusts == 12)
        #expect(profile.followingCount == 34)

        let fallback = try #require(PixivParsers.parseMyProfile(
            #"{"body":{"user":{"id":0,"name":""}}}"#,
            fallbackUserId: 7,
            fallbackName: "名字"
        ))
        #expect(fallback.userId == 7)
        #expect(fallback.name == "名字")
        #expect(fallback.followingCount == nil)
        #expect(PixivParsers.parseMyProfile("{}") == nil)
    }
}
