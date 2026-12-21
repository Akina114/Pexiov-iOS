import Foundation
import Testing
@testable import PexiovCore

@Suite struct PixivisionTests {

    @Test func parseHomeCards() {
        let html = """
        <html><body>
        <article class="_article-card" style="background-image: url(&quot;https://i.pximg.net/card.jpg&quot;)">
          <a href="/zh/a/12286"><div class="_category-label">漫画</div>
          <h3 class="arc__title"><a href="/zh/a/12286">本周 <em>漫画</em> 精选 &amp; 推荐</a></h3></a>
        </article>
        <article class="_article-card">
          <a href="/zh/a/12345"><div class="_category-label">插画</div>
          <h3 class="arc__title"><a href="/zh/a/12345">第二篇</a></h3>
          <div style='background-image: url(//i.pximg.net/two.png)'></div></a>
        </article>
        <article class="_article-card"><a href="/zh/a/999"><h3 class="arc__title"><a></a></h3></a></article>
        </body></html>
        """
        let items = PixivisionParsers.parseList(html, lang: "zh", limit: 10)
        #expect(items.count == 2)
        #expect(items[0].id == 12286)
        #expect(items[0].title == "本周 漫画 精选 & 推荐")
        #expect(items[0].category == "漫画")
        #expect(items[0].coverUrl == "https://embed.pixiv.net/pixivision/zh/a/12286/ogimage.jpg")
        #expect(items[0].url == "https://www.pixivision.net/zh/a/12286")
        #expect(items[1].id == 12345)
        #expect(items[1].coverUrl == "https://i.pximg.net/two.png")
        #expect(PixivisionParsers.parseList(html, lang: "zh", limit: 1).count == 1)
        #expect(PixivisionParsers.parseList("<html></html>", lang: "zh").isEmpty)
    }

    @Test func mangaTagsAndLinks() {
        #expect(MangaTags.isManga("四格漫画"))
        #expect(MangaTags.isManga("MANGA"))
        #expect(MangaTags.isManga("4コマ"))
        #expect(!MangaTags.isManga("插画"))
        #expect(MangaTags.anyManga(["插画", "webtoon"]))

        #expect(PixivLink.parse("https://www.pixiv.net/artworks/123") == .artwork(123))
        #expect(PixivLink.parse("https://www.pixiv.net/en/artworks/456") == .artwork(456))
        #expect(PixivLink.parse("https://pixiv.net/i/789") == .artwork(789))
        #expect(PixivLink.parse("https://www.pixiv.net/users/42") == .user(42))
        #expect(PixivLink.parse("https://www.pixiv.net/member.php?id=43") == .user(43))
        #expect(PixivLink.parse("https://www.pixiv.net/tags/%E7%8C%AB") == .tag("猫"))
        #expect(PixivLink.parse("https://www.pixivision.net/zh/a/12286") == .pixivision(12286))
        #expect(PixivLink.parse("https://pixiv.me/artist") == .me("artist"))
        #expect(PixivLink.parse("https://www.pixiv.net/artworks/abc") == .unknown)
        #expect(PixivLink.parse("https://example.com/artworks/1") == .unknown)
        #expect(PixivLink.parse("pixiv://artworks/1") == .unknown)
        #expect(PixivLink.parse(nil) == .unknown)
    }

    @Test func parseArticleNodesAndTags() {
        let html = """
        <html><head><title>Fallback</title></head><body>
        <nav><a href="/zh/">首页</a></nav>
        <div class="_feature-article-body">
          <h1>文章 &amp; 标题</h1>
          <p>第一段 <a href="https://www.pixiv.net/artworks/777">看作品</a> 尾巴</p>
          <p>重复</p><p>重复</p>
          <img src="//i.pximg.net/a.jpg">
          <img src="https://i.pximg.net/icon.svg" class="icon">
          <img src="data:image/png;base64,xx">
          <blockquote>引用内容</blockquote>
          <ul><li>条目一</li><li>条目二</li></ul>
          <a href="https://example.com/x">外链</a>
          <script>var a = "<p>bad</p>";</script>
          <style>.x{}</style>
        </div>
        <div class="am__tags"><ul>
          <li><a href="/zh/t/%E6%BC%AB%E7%94%BB">漫画</a></li>
          <li><a href="/zh/t/%E6%8F%92%E7%94%BB">插画</a></li>
          <li><a href="/zh/users/1">作者</a></li>
        </ul></div>
        <footer>footer</footer>
        </body></html>
        """
        let article = ArticleHtmlParser.parseArticle(html: html, url: "https://www.pixivision.net/zh/a/1")
        #expect(article.title == "文章 & 标题")
        #expect(article.tags == ["漫画", "插画"])
        #expect(article.nodes.contains(.image(url: "https://i.pximg.net/a.jpg")))
        #expect(!article.nodes.contains(.image(url: "https://i.pximg.net/icon.svg")))
        #expect(article.nodes.contains(.link(text: "看作品", url: "https://www.pixiv.net/artworks/777")))
        #expect(article.nodes.contains(.link(text: "外链", url: "https://example.com/x")))
        #expect(article.nodes.contains(.quote("引用内容")))
        #expect(article.nodes.contains(.bullet("条目一")))
        #expect(article.nodes.contains(.bullet("条目二")))
        #expect(!article.nodes.contains(.text("第一段 看作品 尾巴")))
        // 相邻重复节点去重
        #expect(article.nodes.filter { $0 == .text("重复") }.count == 1)
        #expect(article.title != "Fallback")

        let fallback = ArticleHtmlParser.parseArticle(html: "<html><head><title>只有标题</title></head><body><p>正文</p></body></html>", url: "https://x")
        #expect(fallback.title == "只有标题")
        #expect(fallback.nodes.contains(.text("正文")))
        #expect(ArticleHtmlParser.parseTags("<html></html>").isEmpty)
    }
}
