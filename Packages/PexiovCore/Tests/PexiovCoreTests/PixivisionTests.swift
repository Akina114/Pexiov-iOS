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
          <img src="https://source.pixiv.net/special/seasonal-effect-tag/pixiv-snow-2024/effect.png">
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
        #expect(!article.nodes.contains(.image(url: "https://source.pixiv.net/special/seasonal-effect-tag/pixiv-snow-2024/effect.png")))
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

    @Test func parseIllustWorkBlocks() {
        let html = """
        <html><body>
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__article_thumbnail">
            <img class="aie__image" src="https://embed.pixiv.net/pixivision/zh/a/1/ogimage.jpg">
          </div>
          <div class="article-item _feature-article-body__paragraph">
            <p>导语</p>
          </div>
          <div class="article-item _feature-article-body__pixiv_illust">
            <div class="am__work">
              <div class="am__work__info">
                <a href="https://www.pixiv.net/users/42?utm_source=pixivision" class="am__work__user-icon-container inner-link">
                  <img src="https://i.pximg.net/avatar.jpg" class="am__work__uesr-icon">
                </a>
                <div class="am__work__title-container">
                  <h3 class="am__work__title">
                    <a href="https://www.pixiv.net/artworks/777?utm_source=pixivision" class="inner-link">作品 A</a>
                  </h3>
                  <p class="am__work__user-name">by <a href="https://www.pixiv.net/users/42?utm_source=pixivision" class="author-img-container inner-link">画师 B</a></p>
                </div>
              </div>
              <div class="am__work__main">
                <a href="https://www.pixiv.net/artworks/777" class="inner-link">
                  <img src="https://source.pixiv.net/special/seasonal-effect-tag/pixiv-snow-2024/effect.png" class="am__work__illust am__work__illust--seasonal-effect-animation" />
                  <img src="https://i.pximg.net/work.jpg" class="am__work__illust ">
                </a>
              </div>
            </div>
          </div>
          <div class="article-item _feature-article-body__heading">
            <h3>小标题</h3>
          </div>
        </div>
        <div class="_related-articles">
          <a href="/zh/a/2">相关文章</a>
          <img src="https://i.pximg.net/related.jpg">
        </div>
        </body></html>
        """
        let article = ArticleHtmlParser.parseArticle(html: html, url: "https://www.pixivision.net/zh/a/1")
        #expect(article.nodes.contains(.text("导语")))
        #expect(article.nodes.contains(.heading(level: 3, text: "小标题")))
        let works = article.nodes.compactMap { node -> ArticleWork? in
            if case .work(let work) = node { return work }
            return nil
        }
        #expect(works.count == 1)
        #expect(works.first?.artworkId == 777)
        #expect(works.first?.title == "作品 A")
        #expect(works.first?.artistId == 42)
        #expect(works.first?.artistName == "画师 B")
        #expect(works.first?.imageUrl == "https://i.pximg.net/work.jpg")
        #expect(works.first?.avatarUrl == "https://i.pximg.net/avatar.jpg")
        #expect(works.first?.artworkUrl == "https://www.pixiv.net/artworks/777")
        #expect(works.first?.artistUrl == "https://www.pixiv.net/users/42")
        // 作品块不再拆成标题/画师链接卡和 "by" 文本
        #expect(!article.nodes.contains(.text("by")))
        #expect(!article.nodes.contains(.link(text: "作品 A", url: "https://www.pixiv.net/artworks/777?utm_source=pixivision")))
        // 封面 eyecatch 与相关文章都不进正文
        #expect(!article.nodes.contains(.image(url: "https://embed.pixiv.net/pixivision/zh/a/1/ogimage.jpg")))
        #expect(!article.nodes.contains(.image(url: "https://i.pximg.net/related.jpg")))
        #expect(!article.nodes.contains(.link(text: "相关文章", url: "https://www.pixivision.net/zh/a/2")))
    }

    @Test func parseEmbeddedArticleCard() {
        let html = """
        <html><body>
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__paragraph"><p>正文</p></div>
          <div class="article-item _feature-article-body__article_card">
            <article class="_article-card spotlight">
              <div class="arc__thumbnail-container">
                <a href="https://www.pixivision.net/zh/a/11318">
                  <div class="_thumbnail" style="background-image: url(https://i.pximg.net/cover.png)"></div>
                </a>
                <a href="https://www.pixivision.net/zh/c/illustration">
                  <span class="arc__thumbnail-label _category-label large spotlight">插画</span>
                </a>
              </div>
              <div class="arc__title-container">
                <h2 class="arc__title"><a href="https://www.pixivision.net/zh/a/11318">【期間限定】雪花纷飞</a></h2>
              </div>
              <ul class="am__header-tags">
                <li><a href="/zh/t/8">pixiv</a></li>
                <li><a href="/zh/t/320">雪</a></li>
              </ul>
              <time class="_date">2025.12.24</time>
            </article>
          </div>
        </div>
        </body></html>
        """
        let article = ArticleHtmlParser.parseArticle(html: html, url: "https://www.pixivision.net/zh/a/12341")
        let expected = PixivisionItem(
            id: 11318,
            title: "【期間限定】雪花纷飞",
            category: "插画",
            coverUrl: "https://i.pximg.net/cover.png",
            url: "https://www.pixivision.net/zh/a/11318"
        )
        #expect(article.nodes.contains(.articleCard(expected)))
        #expect(!article.nodes.contains { node in
            if case .link = node { return true }
            if case .text(let text) = node { return text == "pixiv" || text == "雪" || text == "2025.12.24" }
            return false
        })
    }

    @Test func malformedIllustBlockFallsBackToGenericParse() {
        let html = """
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__pixiv_illust">
            <h3 class="am__work__title"><a href="https://www.pixiv.net/artworks/888">没有图的作品</a></h3>
          </div>
        </div>
        """
        let article = ArticleHtmlParser.parseArticle(html: html, url: "https://www.pixivision.net/zh/a/1")
        #expect(!article.nodes.contains { if case .work = $0 { return true }; return false })
        #expect(article.nodes.contains(.link(text: "没有图的作品", url: "https://www.pixiv.net/artworks/888")))
    }

    @Test func parseRelatedArticles() {
        let html = """
        <html><body>
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__paragraph"><p>正文</p></div>
        </div>
        <div class="_related-articles" data-gtm-category="Related Article Latest">
          <h3 class="rla__heading yellow"><a href="/zh/t/1000">橘发相关最新文章</a></h3>
          <ul class="_article-related-card-test-list">
            <li class="arrctl__list-item">
              <article class="_article-related-card-test">
                <a href="https://www.pixivision.net/zh/a/11028" class="arrct__thumbnail-container">
                  <div class="_thumbnail">
                    <img class="thm__image" src="https://i.pximg.net/related-cover.jpg" alt="相关一" loading="lazy">
                  </div>
                </a>
                <div class="arrct__title-container">
                  <h4 class="arrct__title">
                    <a href="https://www.pixivision.net/zh/a/11028">相关特辑一</a>
                  </h4>
                </div>
              </article>
            </li>
            <li class="arrctl__list-item">
              <article class="_article-related-card-test">
                <a href="/zh/a/8741" class="arrct__thumbnail-container">
                  <div class="_thumbnail">
                    <img class="thm__image" src="//i.pximg.net/related-cover-2.jpg" alt="相关二">
                  </div>
                </a>
                <div class="arrct__title-container">
                  <h4 class="arrct__title"><a href="/zh/a/8741">相关特辑二</a></h4>
                </div>
              </article>
            </li>
            <li class="arrctl__list-item">
              <article class="_article-related-card-test">
                <a href="/zh/a/11028" class="arrct__thumbnail-container">
                  <h4 class="arrct__title"><a href="/zh/a/11028">重复条目</a></h4>
                </a>
              </article>
            </li>
          </ul>
        </div>
        </body></html>
        """
        let article = ArticleHtmlParser.parseArticle(html: html, url: "https://www.pixivision.net/zh/a/12083")
        #expect(article.nodes == [.text("正文")])
        #expect(article.related.count == 2)
        #expect(article.related[0].id == 11028)
        #expect(article.related[0].title == "相关特辑一")
        #expect(article.related[0].coverUrl == "https://i.pximg.net/related-cover.jpg")
        #expect(article.related[0].url == "https://www.pixivision.net/zh/a/11028")
        #expect(article.related[1].id == 8741)
        #expect(article.related[1].title == "相关特辑二")
        #expect(article.related[1].coverUrl == "https://i.pximg.net/related-cover-2.jpg")
        #expect(article.related[1].url == "https://www.pixivision.net/zh/a/8741")
    }

    @Test func stripsSignupPromoBlocks() {
        let buttonHTML = """
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__paragraph"><p>正文</p></div>
          <div class="article-item _feature-article-body__heading"><h3>快来注册pixiv，欣赏更多精彩作品吧！</h3></div>
          <div class="article-item _feature-article-body__image">
            <img src="https://i.pximg.net/imgaz/upload/20250131/798978602.png">
          </div>
          <div class="article-item _feature-article-body__paragraph"><div>pixiv上已有一亿多件作品。</div></div>
          <div class="article-item _feature-article-body__button">
            <a href="https://accounts.pixiv.net/signup?source=pixivision">立刻注册pixiv</a>
          </div>
        </div>
        """
        let buttonArticle = ArticleHtmlParser.parseArticle(html: buttonHTML, url: "https://www.pixivision.net/zh/a/1")
        #expect(buttonArticle.nodes == [.text("正文")])

        let paragraphHTML = """
        <div class="_feature-article-body">
          <div class="article-item _feature-article-body__paragraph"><p>正文</p></div>
          <div class="article-item _feature-article-body__heading"><h3>快来注册pixiv，欣赏更多精彩作品吧！</h3></div>
          <div class="article-item _feature-article-body__image">
            <img src="https://i.pximg.net/imgaz/upload/20250131/798978602.png">
          </div>
          <div class="article-item _feature-article-body__paragraph"><div>pixiv上已有一亿多件作品。</div></div>
          <div class="article-item _feature-article-body__paragraph">
            <div><a href="https://accounts.pixiv.net/signup?source=pixivision">&gt;&gt;立刻注册pixiv&lt;&lt;</a></div>
          </div>
        </div>
        """
        let paragraphArticle = ArticleHtmlParser.parseArticle(html: paragraphHTML, url: "https://www.pixivision.net/zh/a/1")
        #expect(paragraphArticle.nodes == [.text("正文")])
    }
}
