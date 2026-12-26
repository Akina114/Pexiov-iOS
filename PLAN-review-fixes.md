# PLAN：Pexiov for iOS 新增与改动代码审查修复清单

> **文档状态**：已全部执行并复核通过（2026-12-27）  
> **基准提交**：`81c94cc`（`v2.2.0`）+ 首批 17 个功能提交（`66be854..c606178`）  
> **当前基线**：`swift test` 256 条（39 suites）通过；`xcodebuild test` XCTest 95 条通过（0 Swift 编译警告）；真机无签名构建 BUILD SUCCEEDED  
> **用途**：供后续开发者或 AI 编码模型按阶段勾选执行；每项任务均标注文件行号、根因、修复方案与验收标准。

---

## 1. 执行约束

1. **禁止**引入任何第三方依赖。
2. 保持 `Packages/PexiovCore` 兼容 macOS 14+（无 UIKit 依赖）。
3. 必须通过 Swift 6 并发检查；**不要**为消除警告新增 `@unchecked Sendable` 或 `nonisolated(unsafe)`。
4. 若新增/删除源码文件，先运行 `xcodegen generate` 同步 `Pexiov.xcodeproj`。
5. 模拟器构建**不要**传 `CODE_SIGNING_ALLOWED=NO`（否则会丢失 entitlements 导致 Keychain `-34018`）。
6. 建议按 **Phase 1 → Phase 4** 分阶段提交（Conventional Commits），每完成一个 Phase 运行验证命令。
7. 新增/修改用户可见文案必须使用 `I18n.t(...)` / `I18n.f(...)`，并同步维护 `Packages/PexiovCore/Sources/PexiovCore/Resources/I18n_{en,hant,ja}.json`。
8. 不要回退或覆盖与本清单无关的工作区改动。

---

## 2. 总览与推荐执行顺序

| 阶段 | 编号 | 优先级 | 模块 | 概要 | 状态 |
| --- | --- | --- | --- | --- | --- |
| Phase 1 | R1 | P0 | Network / Security | `ThrottledSession.coalesceKey` 补齐 `Cookie`，消除跨账号串扰 | `[x]` |
| Phase 1 | R2 | P0 | Auth / WebSession | 切号/登出同步清理 Web 会话、替换而非合并 Cookie、补 `sessionEpoch` | `[x]` |
| Phase 1 | R3 | P0 | WebSession | 校验 `https` + `isPixivDomain` + `path`，固定 `httpShouldHandleCookies = false` | `[x]` |
| Phase 1 | R4 | P0 | WebBrowser | 强制调用 `WebBrowserPolicy.shouldOpenInApp`，收紧域名与路径规则 | `[x]` |
| Phase 1 | R5 | P0 | Repository | `webGet` 在 `onlyR18` 模式下禁止 400/401/403 匿名重试 | `[x]` |
| Phase 1 | R6 | P0 | Storage / Auth | `NovelFavoritesStore` 按账号隔离、接入 `resetAccount()`、串行同步并防静默覆盖 | `[x]` |
| Phase 1 | R7 | P0 | Privacy | 修正 `FeatureLog` 实际记录与隐私声明矛盾，清理导出临时文件 | `[x]` |
| Phase 2 | R8 | P0 | Build / Warnings | 修复 4 处编译警告（`WKNavigationDelegate`、`openExternal`、未使用 `raw`） | `[x]` |
| Phase 2 | R9 | P0 | Navigation | 修复全局 `\.openURL` 吞掉 `app-settings:` 等非 web 协议及劫持外跳浏览器 | `[x]` |
| Phase 2 | R10 | P0 | Gesture / MultiSelect | 修复 `FeedCard` 长按秒取消、`IllustCard`/`IllustTile` 吞点击与批量收藏无节流 | `[x]` |
| Phase 2 | R11 | P0 | Concurrency | 修复 `FeedViewModel`、`FanboxService`、`SearchScreen`、`LoginScreen` 竞态 | `[x]` |
| Phase 2 | R12 | P0 | NovelReader | 修复正文多页/映射插图点击失效 | `[x]` |
| Phase 3 | R13 | P1 | WebBrowser | 更新 `currentURL`、不重建 `WKWebView`、补 `dismantleUIView` 与 `about:blank` 处理 | `[x]` |
| Phase 3 | R14 | P1 | NovelReader | 翻译进度/完成时刷新已处于译文/双语模式的排版 | `[x]` |
| Phase 3 | R15 | P1 | ImageLoader / URL | 收紧 `fanbox` Referer 规则、`imageTasks` 键补 `referer`、校验 `next_url` 边界 | `[x]` |
| Phase 3 | R16 | P1 | Repository | 优化 `cloudWatchlist` 并发/取消/错误处理；修复 `searchNovelPage` 游标越权 | `[x]` |
| Phase 3 | R17 | P1 | Comments | `stampCache` 登出清理；修复翻页/回复竞态、`expandedReplies` 失步与状态卡死 | `[x]` |
| Phase 3 | R18 | P1 | FanboxScreens | `.task(id:)` 补 `auth.userId`、修复分页/翻译竞态与推荐/官方刷新问题 | `[x]` |
| Phase 3 | R19 | P1 | GifEncoder / Log / Storage | `GifEncoder` 加 `autoreleasepool` + 临时文件；日志异步轮转；书签全局上限 | `[x]` |
| Phase 3 | R20 | P1 | Core / Translate / UI | `Fanbox.swift` 解析边界、`GoogleTranslate` 分块、`MultiSelectState` 渲染副作用 | `[x]` |
| Phase 3 | R21 | P1 | Screens | `Detail` / `User` / `Favorites` / `Search` / `ImageViewer` / `SettingsPage` 竞态与状态修复 | `[x]` |
| Phase 4 | R22 | P2 | Perf / Polish / I18n | Formatter 复用、`AsyncImage` 替换、无障碍语义、`I18n.f`、`scrollOffset`、去重触发 | `[x]` |
| Phase 4 | R23 | P2 | Docs / Tests | 移除 `README.md` 过期参数，补齐新模块单测并拆分 `FanboxTests` | `[x]` |

---

## 3. Phase 1：安全、Cookie 与多账号隔离（P0，建议最先完成）

### - [x] R1：`ThrottledSession.coalesceKey` 漏掉 `Cookie`（跨账号串扰）
- **定位**：
  - `Packages/PexiovCore/Sources/PexiovCore/RequestThrottle.swift:507-517`
  - `Pexiov/Services/PixivWebSession.swift:50, 179-203`
- **问题**：`AppHTTP.webSession` 默认 `coalesce: true`，`getText` 手动设置 `Cookie` 头，但 `coalesceKey` 未包含 `Cookie`，切号/刷新 Cookie 时并发同 URL GET 会复用旧账号响应。
- **方案**：在 `coalesceKey` 中加入 `Cookie` 头（或其哈希），或在构造 `AppHTTP.webSession` 时显式传 `coalesce: false`。
- **验收**：在 `ThrottledSessionTests` 新增用例：同 URL 不同 `Cookie` 的并发 GET 不发生合并。

### - [x] R2：切号/登出 Web Cookie 与 CSRF 清理及 `sessionEpoch`
- **定位**：
  - `Pexiov/Services/AuthManager.swift:265-291, 318-389`
  - `Pexiov/Services/PixivWebSession.swift:100-175, 213-259`
- **问题**：
  - `logout()` 用未 await 的 `Task` 异步清理；`storeToken` 切号时完全未清理 `PixivWebSession.shared`。
  - `syncCookies(from:)` 将新 Cookie 与旧 `self.cookies` 合并而非替换。
  - `refreshState()` / `ensureAuth()` 在 `await` 后无 epoch 检查，且将网络/429/5xx 错误误标为 `.expired` / 登录失效。
- **方案**：
  - 提供同步 `clearCredentials()`（清空内存 `cookies`、Keychain、CSRF 缓存、置 `state = .none`），在 `logout()` 及 `storeToken` 检测到账号变更时立即调用；`WKWebsiteDataStore.removeData` 继续异步执行。
  - `syncCookies(from:)` 直接用新抓到的 pixiv cookies 替换旧列表。
  - 新增单调递增 `sessionEpoch`，每次 `clearCredentials` / `syncCookies` / `invalidateAuth` 自增，所有 `await` 返回后先校验 epoch 及 `AuthManager.shared.userId`。
  - 区分 HTTP 401/403（登录失效）与超时/断网/429/5xx（临时错误）。
- **验收**：切号/登出后不会沿用旧账号 Cookie 或 CSRF；弱网/429 不再误报网页登录过期。

### - [x] R3：`PixivWebSession` URL/scheme/path 校验与 CookieJar 隔离
- **定位**：
  - `Pexiov/Services/PixivWebSession.swift:42-48, 70-79, 88, 179-204, 293-303`
- **问题**：
  - `getText` 未校验 `https` 与 `pixiv.net` 域名即附带 `Cookie`。
  - `PersistedCookie` 丢弃了 `isSecure`。
  - 仅在 `cookie != nil` 时设置 `httpShouldHandleCookies = false`（为 `nil` 时污染 `HTTPCookieStorage.shared` 且 `clear()` 未清）。
  - `loadPersistedCookies` 使用 `hasSuffix("pixiv.net")`，会匹配 `evilpixiv.net`。
  - `submit` 未校验 `path` 以单个 `/` 开头。
- **方案**：
  - 提取共享 `static func isPixivDomain(_ domain: String) -> Bool`（`d == "pixiv.net" || d.hasSuffix(".pixiv.net")`），统一用于 `cookieHeader`、`loadPersistedCookies`、`syncCookies` 和 `getText`。
  - `getText` 强制校验 `scheme == "https"` + `isPixivDomain(host)`，且**无条件**设置 `request.httpShouldHandleCookies = false`。
  - `clear()` 同时清理 `HTTPCookieStorage.shared` 中的 pixiv cookies。
  - `PersistedCookie` 保留 `isSecure`（兼容旧存档默认值），`cookieHeader` 按 `isSecure` / `path` 过滤并按 cookie name 去重。
  - `submit` 校验 `path.hasPrefix("/") && !path.hasPrefix("//")`。
- **验收**：非 https / 非 pixiv 域 / `evilpixiv.net` / `//evil.com` 均被拒绝。

### - [x] R4：`WebBrowserScreen` 绕过白名单与 `WebBrowserPolicy` 规则收紧
- **定位**：
  - `Pexiov/Screens/WebBrowserScreen.swift:170-182, 198-204`
  - `Pexiov/Services/WebBrowserPolicy.swift:8-48`
- **问题**：
  - `handlePolicy(_:)` 未调用 `WebBrowserPolicy.shouldOpenInApp(url)` / `isAllowedHost`，页内链接/重定向可把任意第三方站点或 `http://` 加载进带 pixiv Cookie 的 `WKWebView`。
  - `didFinish` 使用 `host.hasSuffix("pixiv.net")` 触发 Cookie 同步。
  - `isExternalAction` 对路径做子串匹配（误伤 `/tags/plans`、`/tags/login`），且漏掉 `login.pixiv.net` / `auth.pixiv.net` / `pay.pixiv.net`。
- **方案**：
  - `handlePolicy` 中调用 `WebBrowserPolicy.shouldOpenInApp(url)`，不允许的域名交 `parent.onExternal(url)` 并返回 `.cancel`。
  - `shouldOpenInApp` 要求 `https`。
  - `didFinish` 复用 `PixivWebSession.isPixivDomain(host)`，并可追踪/取消同步任务。
  - `isExternalAction` 改用精确子域与路径段匹配，补齐 `login` / `auth` / `pay` 等认证支付域。
- **验收**：内置浏览器内点击第三方链接自动外跳；`/tags/plans` 等正常标签页不被误拦截；`evilpixiv.net` 不触发 Cookie 同步。

### - [x] R5：`webGet` 禁止在 `onlyR18` 模式下剥离 Cookie 匿名重试
- **定位**：
  - `Pexiov/Services/PixivRepository.swift:691-719, 827, 854`
- **问题**：Cookie 失效返回 400/401/403 时 `webGet` 去掉 `Cookie` 匿名重试，绕过 `onlyR18` 必须登录的保护。
- **方案**：给 `webGet` 增加 `allowAnonymousRetry: Bool = true` 参数，并校验 `isPixivDomain` 后再附加 `Cookie`；在 `searchWeb` / `searchNovelWeb` 的 `onlyR18 == true` 分支传入 `false`。
- **验收**：`onlyR18` 搜索在 Cookie 过期时直接抛出登录过期错误，不再匿名重试。

### - [x] R6：`NovelFavoritesStore` 多账号隔离与持久化安全
- **定位**：
  - `Pexiov/Services/NovelFavoritesStore.swift:6-55`
  - `Pexiov/App/PexiovApp.swift:74-86`
- **问题**：无 `userId` 隔离且未调用 `resetAccount()`（B 账号取消收藏会删 B 账号书签）；并发 `toggle` 无序且先结束的任务提前移除 `syncing`；丢弃远端错误；解码失败静默置空后覆盖原数据；将 `embeddedImages` / `tagTranslations` / `description` 全存 `UserDefaults`。
- **方案**：
  - 按 `userId` 隔离并接入 `resetAccount()`。
  - 按小说 ID 串行化/代数控制同步请求，检查账号 epoch；处理错误并回滚/提示。
  - 写入前剥离大字段并限制总数，迁至 Application Support 原子 JSON 文件；解码失败记日志并备份原文件而非直接覆盖。
- **验收**：切换账号后小说收藏隔离干净；快速连点收藏/取消不乱序；远端失败有提示或回滚。

### - [x] R7：`FeatureLog` 隐私脱敏与临时文件清理
- **定位**：
  - `Pexiov/Screens/FeatureLogScreen.swift:47, 72`
  - `Pexiov/Services/AppRouter.swift:110, 115, 117, 129`
  - `Pexiov/Screens/DetailScreen.swift:240`
  - `Pexiov/Services/FeatureLogRecorder.swift:82, 94-110`
- **问题**：UI 承诺不记录敏感信息，但实际记录了原始 FANBOX 搜索词、标签、完整 URL 路径，且 `recordHistory == false` 时仍记录详情页作品 ID；清空日志未删 `tmp/Pexiov-feature-logs.txt`。
- **方案**：`AppRouter` 仅记录路由类型（去掉原始 query/tag/敏感 path）；`DetailScreen` 尊重 `recordHistory`；`FeatureLogRecorder.clearAll()` 删除导出的临时文件。
- **验收**：开启日志操作搜索/标签/隐私作品后导出文件，不包含搜索词、标签名或敏感路径。

---

## 4. Phase 2：编译警告、显性回归与核心并发竞态（P0）

### - [x] R8：清零 4 处新增编译警告
- **定位**：
  - `Pexiov/Screens/LoginScreen.swift:252-256`
  - `Pexiov/Screens/WebBrowserScreen.swift:185-189`
  - `Pexiov/Services/WebBrowserPolicy.swift:50-53`
  - `Pexiov/Services/PixivWebSession.swift:332`
- **方案**：
  - 两处 `decisionHandler` 类型改为 `@escaping @MainActor (WKNavigationActionPolicy) -> Void`。
  - `WebBrowserPolicy.openExternal(_:)` 标记 `@MainActor`。
  - 删除或使用 `PixivWebSession.swift:332` 的未使用变量 `raw`。
- **验收**：Simulator 构建不再出现上述 4 条警告。

### - [x] R9：修复全局 `\.openURL` 覆盖副作用
- **定位**：
  - `Pexiov/App/PexiovApp.swift:65-68`
  - `Pexiov/Screens/NotifyScreen.swift:50-51`
  - `Pexiov/Screens/DetailScreen.swift:386`
  - `Pexiov/Screens/UserScreen.swift:225`
  - `Pexiov/Screens/NovelReaderScreen.swift:851`
- **问题**：返回 `.handled` 吞掉了 `app-settings:`（系统设置跳转失效）与 `mailto:`/`tel:`；且“在浏览器打开”按钮被劫持进了内置浏览器。
- **方案**：`OpenURLAction` 中对非 `http`/`https` URL 返回 `.systemAction`；显式“在浏览器打开”按钮直接调用 `WebBrowserPolicy.openExternal(url)`。
- **验收**：`NotifyScreen` 可正常打开系统设置；详情/作者/小说页“在浏览器打开”跳 Safari。

### - [x] R10：修复多选长按手势回归与批量操作
- **定位**：
  - `Pexiov/Screens/FeedScreen.swift:854-863, 921-927`
  - `Pexiov/Components/IllustCard.swift:20, 120-133`
  - `Pexiov/Components/IllustTile.swift:26, 131-144`
  - `Pexiov/Components/MultiSelect.swift:66-82, 160-179`
  - `Pexiov/Screens/FavoritesScreen.swift:436`、`RecommendScreen.swift:206`、`SearchScreen.swift:624`
- **方案**：
  - `FeedCard` 抑制长按触发后的那一次抬手点击，避免选中后立刻反选。
  - `IllustCard` / `IllustTile` 将粘滞 `longPressFired` 改为短窗口时间戳/自动复位逻辑；列表 `ForEach` 优先使用 `\.element.id`（去重后）避免删改后串位。
  - `FavoritesStore` 提供批量收藏/取消方法（合并写盘 + 限流/队列同步），`MultiSelectOverlay` 展示真实成功/跳过/失败统计。
- **验收**：1 列/2 列长按均可稳定选中 1 项且下一次点击正常响应；批量操作 30+ 项不爆发并发 429。

### - [x] R11：修复核心异步并发竞态
- **`FeedViewModel`**（`Pexiov/Services/FeedViewModel.swift:167-239`）：
  - 增加请求 token/UUID；`Task.isCancelled || owner != account` 时在 `do` 和 `catch` 都直接 `return`，**不得**清空新请求的 loading 或置 `followNovelsEnd = true`。
  - `reset: true` 真实失败时暴露错误状态而非 `followNovelsEnd = true`。
- **`FanboxService`**（`Pexiov/Services/FanboxService.swift:199-291`）：
  - 写 `creatorCache`/`feedCache` 前复核 `Task.isCancelled` 与 `await currentOwner() == owner`。
  - `followingFeed()` 分块循环检查取消，从 `withTaskGroup` 传播 `CancellationError`；有子请求失败时不缓存残缺结果 10 分钟。
- **`SearchScreen`**（`Pexiov/Screens/SearchScreen.swift:1091-1255`）：
  - 增加单调 `searchGeneration` 并保存/取消 `loadMoreTask`；在 `search()`（含 `wantNovel`）与 `loadMore()` 的每个 `await` 后校验 `!Task.isCancelled && gen == searchGeneration`。
- **`LoginScreen`**（`Pexiov/Screens/LoginScreen.swift:159-220`）：
  - `handleCode` 增加 `!browserWorking` 守卫；启动 `browserLogin()` 或 `onDisappear` 时停止 WebView 加载并置空 `navigationDelegate`。
  - 重新网页登录时清旧 Cookie（或依赖 R2 替换逻辑），避免共享 `codeVerifier` 与旧 Cookie 冲突。
- **验收**：快速切 tab/切号/重搜/滚底翻页/切换登录方式均不串数据、不卡 loading。

### - [x] R12：修复小说正文插图点击失效
- **定位**：
  - `Pexiov/Services/NovelTextLayout.swift:454, 466`
  - `Pexiov/Services/NovelReaderModel.swift:388-401`
  - `Pexiov/Screens/NovelReaderScreen.swift:1048-1062`
- **方案**：`pexiov-image://` 链接直接写入规范 `resolved.id`，或在 `openInlineImage` 中通过 `model.embeddedImages[imageId]` / 截取 `"-"` 前缀解析后再查 `orderedReaderImages()`。
- **验收**：含 `[pixivimage:12345-2]` 或 `novelImageId != key` 的小说插图点击可正常打开大图。

---

## 5. Phase 3：稳定性、生命周期与分页完善（P1）

### - [x] R13：`WebBrowserScreen` 状态与生命周期
- **定位**：`Pexiov/Screens/WebBrowserScreen.swift:16-158, 171-177`
- **方案**：通过 `onURLChange` 在 `didCommit`/`didFinish` 更新 `currentURL`（防 `lastURL` 重复 load）；去掉 `.id(reloadToken)` 改用 coordinator 调 `webView.reload()`；实现 `dismantleUIView` 调用 `stopLoading()` 并置空 delegate；放行 `about:blank`（继续拦 `javascript:`/`data:`/`blob:`），明确处理非 web scheme；补充下载策略。

### - [x] R14：小说翻译进度/完成自动刷新排版
- **定位**：`Pexiov/Services/NovelReaderModel.swift:254-280, 364-370`、`Pexiov/Screens/NovelReaderScreen.swift:153-158, 1066-1079`
- **方案**：增加 `translationRevision`（检查点/完成时自增），在 `NovelReaderScreen` 的 `.onChange` 与 `rebuildIfNeeded` 中观察该值。

### - [x] R15：`ImageLoader` Referer 收紧与合并键修正 + `next_url` 边界校验
- **定位**：
  - `Pexiov/Services/ImageLoader.swift:96-123, 175-182`
  - `Packages/PexiovCore/Sources/PexiovCore/PixivUrls.swift:101-128`
  - `Pexiov/Services/PixivRepository.swift:86-87, 549, 958, 970, 993`
- **方案**：
  - `defaultReferer(for:)` 收紧为 `fanbox.cc` / `*.fanbox.cc` 或 `pximg.net` / `*.pximg.net` 且 path 含 `/fanbox/`。
  - `imageTasks` 合并键补入 `referer`（与 `dataTasks` 一致）。
  - 所有 `next_url` 校验改用 `URLComponents`（`https` + exact host `app-api.pixiv.net` + exact path），同步补上 `searchBatch` 的校验。

### - [x] R16：`cloudWatchlist` 并发与取消、`searchNovelPage` 游标越权
- **定位**：`Pexiov/Services/PixivRepository.swift:229-279, 970`
- **方案**：
  - `cloudWatchlist` 改为有界并发（4–6 路），取消时抛 `CancellationError`，失败项不再静默生成空白标题占位。
  - `searchNovelPage` 在 `sort == 0 && !premium` 时忽略/清空旧 `cursor`，防止绕过非会员分页限制。

### - [x] R17：`CommentsService` 与 `CommentsView` 收口
- **定位**：
  - `Pexiov/Services/CommentsService.swift:10, 46-63`
  - `Pexiov/Screens/CommentsView.swift:131-146, 176-178, 305-370, 405, 464-468, 508-555, 769-855`
- **方案**：
  - `stampCache` 按 `userId` 隔离或在登出/切号时清理。
  - `CommentsFeedModel` 增加代数 token，避免 `loadMore`/`loadReplies` 覆盖 `loadInitial(force: true)`，并在 `loadInitial(force: true)` 时清空 `expandedReplies`；展示 `loadMoreError` 重试入口；`loadReplies` catch 检查 `!Task.isCancelled`。
  - `loadStampsIfNeeded` / `sendText` / `sendStamp` / `deleteComment` 使用 `defer` 重置状态标志，避免取消后永久卡死；删除时加禁用态/进度提示。
  - 尊重 `comment.editable`；`InlineCommentsView` 按 `(novel, workId)` 过滤变更通知；加载第 2+ 页回复时不隐藏已有回复；auto-compose `sleep` 后检查取消；移除未使用的 `ScrollViewReader`。

### - [x] R18：`FanboxScreens` 多账号、分页与翻译修复
- **定位**：`Pexiov/Screens/FanboxScreens.swift:80, 124, 252-274, 682, 734-765, 896-920, 995, 1292-1328, 1453-1455`
- **方案**：
  - `FanboxHomeScreen` 与 `FanboxFollowingScreen` 的 `.task(id:)` 补入 `auth.userId`，切号清空旧状态。
  - `FanboxCreatorScreen` 分离 `postsLoading`（不再在 `creator` 返回后提前 `loading = false` 闪烁空态）；两处 `loadMore` 增加代数 token 并用 `defer` 重置 `loadingMore`。
  - `translatePost` 保存并取消任务句柄 + 校验代数/postId，失败判断补上 `translatedExcerptValue == nil`。
  - `loadMoreRecommended` 失败回退 `limit` 或显示尾部错误；`followError` 在非空列表刷新失败时也给出非阻塞提示；`loadOfficial` 允许手动刷新。
  - `resolvedImage` 不再回退显示首图（缺失时展示占位）。

### - [x] R19：`GifEncoder`、`FeatureLogRecorder`、`NovelBookmarksStore` 资源与安全
- **定位**：
  - `Pexiov/Services/GifEncoder.swift:15-55`
  - `Pexiov/Services/FeatureLogRecorder.swift:83-110, 153-183`
  - `Pexiov/Services/NovelBookmarksStore.swift:23-30, 56-77`
- **方案**：
  - `GifEncoder` 每帧包 `autoreleasepool` + `try Task.checkCancellation()`，改为 `CGImageDestinationCreateWithURL` 输出到临时文件。
  - `FeatureLogRecorder` 写盘迁至后台串行队列/actor 并复用 `FileHandle`；增加文件大小上限与轮转保留；`recoverIfNeeded` 校验文件名（防 `/`、`..`）并截断至 `maxPreviewEntries`；`combinedLogURL()` 移出主线程。
  - `NovelBookmarksStore` 增加全局条数上限与摘录长度上限，迁出 `UserDefaults` 至原子 JSON 文件，解码失败记录日志并备份而非静默覆盖。

### - [x] R20：`Fanbox.swift` 解析、`GoogleTranslate` 分块、`MultiSelectState`
- **定位**：
  - `Packages/PexiovCore/Sources/PexiovCore/Fanbox.swift:353-363, 418-441, 483-505, 547, 706-785`
  - `Pexiov/Services/GoogleTranslate.swift:27-65, 84-107`
  - `Pexiov/Components/MultiSelect.swift:46-57, 98-101, 156`
- **方案**：
  - `Fanbox.swift`：拒多级子域与子域 `/plans`；`digits` 限 ASCII `'0'...'9'`；`sort` 做 URL 编码；`creatorId` 为空时不以展示名兜底；补 `CFBooleanGetTypeID()`；静态缓存正则；只解出 `&amp;` 补齐 `&quot;`/`&#39;`；锚定 `href=`/`src=` 属性边界；校验图片/文件/嵌入 URL 的 `http`/`https` scheme。
  - `GoogleTranslate`：区分硬拆与换行边界（硬拆段以 `""` 拼接）；纯空白分块直接透传；传播 `CancellationError` 并记录非 2xx 错误。
  - `MultiSelectState`：`selectedIllusts(from:)` 改为只读（不在 `body` 中修改 `cache`），在点击闭包内读取；列表变化时清理失效 ID。

### - [x] R21：其余页面并发、状态与 UX 修正
- **`DetailScreen`**（`Pexiov/Screens/DetailScreen.swift:862-1117`）：保存并取消 `relatedTask` 与 `gifTask`，写入前校验 `illust.id`。
- **`UserScreen`**（`Pexiov/Screens/UserScreen.swift:93-95, 173, 283-430`）：`load()` / 分页增加代数与取消检查；拆分 `illustLoadFailed` 与 `novelLoadFailed`，插画列表为空且失败时渲染重试按钮。
- **`FavoritesScreen`**（`Pexiov/Screens/FavoritesScreen.swift:104-139, 284-303`）：切子 tab/标签时调 `selection.cancel()`；`novelRemoteLoading` 加取消/代币校验。
- **`SearchScreen`**（`Pexiov/Screens/SearchScreen.swift:105-115`）：在 `search()`、切 `searchType`、改筛选/`onlyR18` 时调 `selection.cancel()`。
- **`ImageViewerScreen`**（`Pexiov/Screens/ImageViewerScreen.swift:292-310, 868-949`）：`clampedOffset` 按 `.fit` 实际矩形限制；比例任务补取消并按 URL 重置；竖向阅读用稳定 `pageMaxPixel`。
- **`SettingsPageScreen`**（`Pexiov/Screens/SettingsPageScreen.swift:295-327, 372-386`）：`updateOnlyR18(true)` 联动 `r18Enabled` 变化时调 `syncViewingRestrict()`；串行/代数化账号设置同步任务。
- **`NovelReaderModel`**（`Pexiov/Services/NovelReaderModel.swift:70-72, 405-442`）：保存并取消 `hydrateEmbeddedImages()` 任务。

---

## 6. Phase 4：性能、细节打磨、文档与测试（P2）

### - [x] R22：性能、UI/UX 与本地化打磨
- [x] `FanboxComponents.swift:52-66`：静态复用 `ISO8601DateFormatter` / `DateFormatter`，不在 `body` 重复创建。
- [x] `FanboxService.swift:286-299`：静态复用 formatter，排序前预计算时间戳。
- [x] `NovelParsers.swift:56-60`：先强转再 `??`，避免 JSON `null`（`NSNull`）阻止回退到 `bodyObj`。
- [x] `Comments.swift:69-116`：`stampURL` 校验并编码 `stampId`；`parseStamps` 返回 trim 后结果；`parseComments` 对 `userName` 先 trim 再判空。
- [x] `SettingsStore.swift:134-137`：`init()` 补齐 `onlyR18` 与 `r18Enabled` 一致性修正。
- [x] `PixivWebSession.swift:360`：`parseWebUid` 补 `CFBooleanGetTypeID()`；抽离与 `CommentsService` 重复的错误映射 helper。
- [x] `CommentsView.swift:216-225, 741-751`：表情图改用 `RemoteImage`（复用 Referer 与缓存）。
- [x] `FanboxScreens.swift:56, 391, 557, 842, 981, 1086`：接入 `trackScrollOffset` 驱动 `DetailTopBar`。
- [x] `NovelReaderScreen.swift:731`：`I18n.t("第 \(...) 节")` 改为 `I18n.f("第 {0} 节", ...)`；按需确认单节多书签需求。
- [x] `IllustCard.swift:55-134`：补 `.accessibilityAddTraits(.isButton)`。
- [x] `PexiovApp.swift:74-86`：合并 `isLoggedIn` 与 `userId` 的两个 `.onChange`，消除启动/切号重复触发 `refreshState()` 与 `resetAccount()`。
- [x] `MultiSelect.swift:162`：统一用 `I18n.f(...)` 格式化计数文案。

### - [x] R23：文档与测试补齐
- [x] `README.md:184`：移除代码已不支持的 `-pexiovReaderTOC YES`（或补回实现）。
- [x] `Packages/PexiovCore/Tests/PexiovCoreTests/FanboxTests.swift:159-208`：将混入的 `NovelParsers` / `PixivUrls` 用例移回对应测试文件。
- [x] 补齐单元测试覆盖：
  - `ThrottledSessionTests`：不同 `Cookie` 不合并。
  - `CommentParsers`（含 `stampURL` 编码、`userName` trim、异常 JSON）。
  - `FanboxLink.parse`（多级子域、Unicode 数字、`/plans`、`http://`、非法 ID）与 `FanboxParsers`（空/`null` 响应、`parseEmbed` 实体与属性边界、`sort` 编码、URL scheme 过滤）。
  - `WebBrowserPolicy`（`shouldOpenInApp`、`isExternalAction` 路径段边界、`http://` 拒绝）。
  - `GoogleTranslate` 分块/空白块/`parse` 边界。
  - `PixivWebSession`（`isPixivDomain`、`parseWebUid` 布尔陷阱、`parseCSRFToken`、401/403 vs 网络错误映射）。

---

## 7. 统一验证命令

每完成一个 Phase 或全部收口后执行：

```bash
# 1. 如增删了源码文件先同步工程
xcodegen generate

# 2. Core 单测（macOS 14+）
swift test --package-path Packages/PexiovCore

# 3. iOS Simulator 构建（不加 CODE_SIGNING_ALLOWED=NO，确认无新增警告）
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build

# 4. iOS Simulator 测试
xcodebuild test -scheme Pexiov -destination 'platform=iOS Simulator,name=iPhone 17'
```

---

## 8. 复核与验收记录（2026-12-27）

- 逐项对照源码核实 R1–R23：R1–R8、R10–R23 原代码已实现；R9 剩一处遗漏（`AccountScreen`「在浏览器打开账号主页」仍走全局 `openURL` 进内置浏览器），本轮已改为 `WebBrowserPolicy.openExternal`。
- 复核中额外发现并修复了 3 个真实状态/竞态缺陷（均已补单测）：
  1. `PixivWebSession.invalidateAuth()` 原先递增 `sessionEpoch`：写接口 CSRF 失效重试会让并发在途只读请求被误判「登录状态已更新」而失败；现只清 CSRF 缓存、不动会话世代号。
  2. `WebFailureMapping.generic` 未把 HTTP 401 判为登录失效（无 message 或 HTML 401 时不触发 CSRF 重试）；现 401 与登录文案一并归入 `needLogin = true`。
  3. `FavoritesStore` 在途任务表只按作品 id 索引：切号后旧任务收尾会误删同 id 新任务的 `pendingTasks`/`pendingIDs`；现按任务 UUID token 归属清理，`mayHaveChanged` 也只在云端写成功后置位。
- 新增测试与测试接缝（生产默认参数不变）：
  - `PexiovTests/ServiceStateMachineTests.swift`（13 条）：令牌续期单飞 / 登出或新登录后在途续期与换码结果被丢弃 / `invalid_grant` 登出；网页 Cookie 过滤 / 401 vs 429·5xx·断网分类 / 401 CSRF 强刷重试一次 / 非 JSON 200 不当成功 / `invalidateAuth` 不打断并发只读；收藏失败保留本地与重试 / 取消失败保留本地 / 切号旧任务不误删新任务跟踪状态。
  - Core 新增 `parseIsFollowing` 与网页页面 URL 构造器单测；`isFollowing` 不再用正则解析 JSON，硬编码 pixiv 页面地址收口到 `PixivUrls`，`UpdateChecker` 改走 `AppHTTP.webPageSession`。
- 超大 UI 文件纯结构拆分（无行为改动）：`FanboxScreens.swift`（1616 行）拆为 `FanboxScreens.swift`（首页/关注，472 行）、`FanboxDiscoveryScreens.swift`（搜索/标签，376 行）、`FanboxCreatorAndPostScreens.swift`（创作者/投稿详情，774 行）；`CommentsView.swift`（940 行）拆为 `CommentsView.swift`（内嵌评论与通知，172 行）、`CommentsComponents.swift`（评论行，114 行）、`CommentsScreen.swift`（列表状态与完整评论页，658 行）。
- 验证结果：`swift test`（Packages/PexiovCore）256 条 / 39 suites 通过；`xcodebuild test`（iPhone 17，iOS 27.3）XCTest 95 条通过、0 失败、0 Swift 编译警告；`generic/platform=iOS` 无签名构建 BUILD SUCCEEDED；模拟器 `-pexiovInitialRoute settings` / `fanbox` 启动冒烟正常。
