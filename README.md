<p align="center">
  <img src="assets/app-icon.png" alt="Pexiov app icon" width="160" height="160">
</p>

# Pexiov for iOS

非官方 pixiv 排行 / 推荐 / 搜索 / 收藏 / 小说客户端 —— **Pexiov** 的原生 iOS 复刻版。

> 本项目 fork 自 [Rinrroy/Pexiov](https://github.com/Rinrroy/Pexiov)（Android / Kotlin + Jetpack Compose 原版），按 AGPL-3.0 协议开源。
> 与 pixiv 官方无关；排行数据来自 pixiv 公开网页接口，登录走官方 OAuth PKCE，不经过任何第三方服务器，也不包含统计 SDK。请遵守 pixiv 服务条款，控制请求频率。

## 来源与开源规范

- **上游项目**：[Rinrroy/Pexiov](https://github.com/Rinrroy/Pexiov)（Android，Kotlin + Jetpack Compose，AGPL-3.0），版权归 Rinrroy 与上游贡献者所有。
- **本项目**：**Pexiov for iOS**，由 Akina114 与贡献者以 Swift 6 + SwiftUI 独立重写，是面向 iOS 17.0+ 的非官方移植 / fork；不是 pixiv 或上游作者的官方 iOS 客户端。
- **许可证**：GNU Affero General Public License v3.0（AGPL-3.0）。完整条款见 [LICENSE](LICENSE)，版权与归属声明见 [NOTICE](NOTICE)。再分发或修改本项目时，请保留上游归属、许可证与 NOTICE，并按 AGPL-3.0 的要求提供对应源码。
- **移植范围**：pixiv 接口口径、URL 规则、解析规则、搜索规则、原图推导、小说解析与 AI 翻译逻辑对照上游实现；界面与交互按原生 iOS 重写（Liquid Glass Dock、原生转场、深色主题等），差异见 [DIFFERENCES.md](DIFFERENCES.md)。
- **非官方与隐私**：与 pixiv 官方无关；排行数据来自 pixiv 公开接口；登录走官方 OAuth PKCE，不经过第三方中转；不内置任何 API Key / Token，不包含统计 SDK；AI Key 与登录令牌只存本机 Keychain。
- **上游致谢**：NexioUI、SoftGlass、miuix 等设计参考与依赖归属见应用内「关于」页及上游 README，各自许可证归其作者所有；应用图标沿用上游图标设计（Alittlejelly）。

## 技术栈

| Android 原版 | iOS |
| --- | --- |
| Kotlin 2.5 + Jetpack Compose | Swift 6 + SwiftUI（Xcode 26，iOS 17.0+） |
| NavHost + NexioNavStack | `NavigationStack` + `AppRouter` |
| OkHttp + Gson | `URLSession` + `Foundation` / `Codable` |
| SharedPreferences | `UserDefaults`（`PrefsKeys` → `SettingsStore`） |
| Android Keystore / SecurePrefs | Keychain（AI Key 与登录令牌只存本机钥匙串） |
| WebView + PKCE 登录 | `ASWebAuthenticationSession`（回调 scheme `pixiv`） |
| MediaStore 存相册 | `PHPhotoLibrary` |
| Coil | 自写 `ImageLoader`（带 Referer 的内存 + 磁盘缓存） |
| Palette | 亮度量化直方图取主色（`ImageProcessing.dominantCardColor`） |
| NexioUI / SoftGlass / Backdrop / miuix | SwiftUI Material + 高光自绘 + Metal shader（`Shaders.metal`）；Dock 使用 iOS 26 原生 Liquid Glass（`.glassEffect`） |

零第三方依赖。

## 工程结构

```
Pexiov.xcodeproj          Xcode 工程（由 project.yml 经 XcodeGen 生成）
project.yml               XcodeGen 描述文件
Config/Info.plist         应用 Info.plist
Pexiov/                   iOS 应用目标（SwiftUI）
  App/                    PexiovApp + RootView（NavigationStack 路由）
  Theme/                  语板、文本样式、Haptics、SVG 路径（应用图标）
  Services/               设置 / 材质档 / Keychain / AuthManager / PixivRepository /
                          ImageLoader / Favorites / Bookmark / DownloadQueue /
                          AI 设置与翻译 / 漫画翻译与嵌字 / 通知 / 后台刷新 / 更新检查
  Components/             玻璃与控件、顶栏、底栏、侧栏、卡片、倒影玻璃、瀑布流、日历
  Screens/                Recommend / Ranking / Search / Detail / ImageViewer / User /
                          Novel / NovelReader / Pixivision / Collections / Series / Feed / Following /
                          Favorites / History / Mutes / Downloads / Account / Notify /
                          Onboarding / AI / Login / About / Settings / MainContainer
  Resources/              Assets.xcassets（AccentColor；AppIcon PNG 由 base64 在构建时还原）、
                          AppIcon-1024.png.base64、Shaders.metal
Packages/PexiovCore/      纯 Swift 核心库（不依赖 UIKit，可 macOS 单测）
  Sources/PexiovCore/     Models / PixivUrls / PixivParsers / SearchRules / SearchQuery /
                          PixivOriginal / NovelParsers / NovelBlocks / NovelReaderStyle /
                          Pixivision / AiCore / AuthCore / Manga / MangaInk / MangaTextLayout /
                          ReleasePage / TagCoverCache / I18n / ErrorText 等
PexiovTests/              XCTest 单元测试（对照原项目 app/src/test）
```

`Packages/PexiovCore/Tests/PexiovCoreTests` 是与 `PexiovTests` 等价的 Swift Testing 套件，方便在只有
CommandLineTools 的环境里用 `swift test` 直接跑（没有 XCTest.framework 时）。

## 功能

- 首次使用引导：语言（简 / 繁 / 英 / 日 + 跟随系统）、使用声明、默认启动页、收藏手势练习、外观设置与完成确认；可从设置重看，已有数据升级不强制重看
- 主页五个 tab：推荐 / 排行 / 动态 / 星标 / 我的；默认启动页可设；五个页面分别保存顶栏滚动状态
- 推荐：插画 / 漫画 / 小说三栏（分别 `v1/illust/recommended`、`v1/manga/recommended`、`v1/novel/recommended`），各自 `next_url` 续页、下拉刷新；插画栏顶部 Pixivision 特辑轮播
- 排行：日 / 周 / 月 / 原创，按天翻榜 + 日历选日期（Asia/Tokyo，上限 T-2）；R-18 排行（登录 + 设置开关后可见，四档可切、可翻日期）；热门标签横条
- 排列可调：1~5 列（单列大卡 / 2–5 列非对称瀑布流，高度按原始宽高比）；行高紧凑 / 标准 / 宽松
- 网格卡片：完整封面 + 底部倒影玻璃模糊带（标题 / 作者 / 收藏数 / 名次）+ 倒影主色、加载中灰卡脉冲 + 资源齐后整体淡入
- 搜索：插画·漫画 / 小说 / 用户；关键词与 `#标签` 语法（多个 `#标签` 同时满足，混写时先按关键词搜索再由本机按标签筛选）；热度 / 最新 / 最早排序（非会员热度前 30，会员可跟随游标翻页）；筛选面板（收藏门槛 0–10万+、浏览量、时间范围）；标签联想、插画 / 小说分开的热门标签墙（长按收藏到「我的标签」）、搜索历史单条删除、PID 直开详情；用户分类未搜索时展示推荐用户卡（头像 / UID / 关注态 / 最多 3 张 R-18 过滤预览），搜索结果同样用预览卡；标签词条卡（仿 pixiv 标签页：封面取热门第一且过滤 R-18 / R-18G、标签名 + 译名、作品数量、收藏 / 分享标签，摘要配了 AI 翻译时自动译成界面语言并缓存，可展开看完整详述与可点击的相关标签）
- 作品详情：多页主图 + 缩略条 + 页码角标；数据卡（浏览 / 收藏 / 点赞 + 类型 · 尺寸 · 发布时间 · 分级 · AI 生成）；标题 / 作者信息卡默认展开，直接显示带译文的标签胶囊、PID 点击复制、简介；系列连读；作者的其他作品；相关推荐；底部操作栏（下载 / 在浏览器打开 / 分享 / 查看大图 · 查看封面 ↔ 回到顶部）；被屏蔽占位页与逐条解除
- 全屏看图：双击 / 捏合 / 平移；左右翻页 / 竖读、缩略条跳页；保存当前页 / 全部 / 选择页码下载；漫画逐页 AI 翻译（MangaInk 本机字迹检测 + 视觉模型 + 原位嵌字，支持横排 / 竖排 / 连体与异形气泡、全彩气泡底色、补译漏字、3 路并发、译文按页缓存，可切换原文 / 译文）
- 星标 / 收藏：未登录时只写本地星标；登录后点爱心与云端双向同步（pixiv 未收藏则加私密收藏，已收藏保持原状态；再点取消会删除 pixiv 收藏，失败保留本地并提示）；「我的 → 账号」提供「同步公开收藏」「同步私密收藏」全量拉取（公开 / 私密快照落本地，爱心按云端状态点亮），以及「登录后自动同步本地星标」开关（默认开，登录/启动时把待同步的本地星标逐个补存为 pixiv 私密收藏，已有收藏和标签不变）；收藏编辑器（公开 / 私密、标签、删除账号收藏）保存后同步更新本地爱心与公开 / 私密快照；特辑作品爱心会异步补全分级/标签/尺寸；本地列表合并公开快照 + 私密快照 + 本地星标，另有公开 / 私密列表与标签 / 未分类筛选；同步未确认可重试
- 动态：关注者 / 追更列表 / 好P友 / 最新四栏，好P友与最新再分插画·漫画 / 小说；1–4 列可调，可在动态齿轮里隐藏追更列表 / 好P友 / 最新；关注的作者（公开 / 匿名分组 + 作品缩略图）；关注 / 取关
- 珍藏册：网页端收藏集按推荐标签筛选、刷新、翻页；册内插画应用内打开、小说跳转浏览器
- 系列追更：漫画 / 小说系列目录与追更架，检查更新、已读 / 未读、取消追更
- 浏览历史：作品 / 画师 / 小说记录，小说段落级进度与续读；清空历史同时清掉小说进度
- 屏蔽管理：作品 / 小说 / 画师 / 标签本地屏蔽，详情 / 小说 / 画师页入口，屏蔽管理解除；R-18 / R-18G / AI 内容开关
- 下载：应用内下载队列（暂停 / 继续 / 单项与批量重试 / 清除已完成 / 重启续跑），按类型分目录、按标题命名；原图保存到相册（`PixivOriginal.candidates` 反推原图，jpg → png → gif 依次尝试）；小说导出 txt
- 小说：详情（封面 / 统计 / 简介可翻译 / 系列 / 标签译文）与沉浸式阅读器（章节 / 目录 / 左右翻页与上下滚动 / 字号行距段距字重字体 / 纸面与日夜 / 边距缩进 / 注音与着重号 / 插图占位 / 内链外链 / 断点续读）；AI 整篇翻译可在阅读器内直接切换（两组 OpenAI 兼容服务 + Ollama，可导入 prompt-inject.md / dsh-purge JSON 规则，断点续译、拒译识别、单段重试）
- 通知：通知管理页（关注新作 / 追更 / Pixivision / 下载 / 更新分组开关，仅 Wi-Fi、夜间静默 23:00–07:00、检查频率）；本地通知点击跳转（下载队列 / 系列 / 作品 / 特辑 / 发布页）；后台刷新 `BGAppRefreshTask`
- 画师主页：资料卡 + 插画 / 漫画 / 小说按发布时间混排（插画两列、小说整行）+ 插画与小说各自触底续页 + 圆形加号 / 对勾关注按钮 + 简介里的链接可点击交给浏览器 + 顶栏在浏览器打开
- 账号 / 登录：pixiv OAuth PKCE（`ASWebAuthenticationSession`）+ refresh_token 续期；Refresh Token 直接登录 / 导出 / 换新凭证；账号资料卡
- 更新检查：优先读取 GitHub 发布页（`/releases/latest` 跳转取版本 + `/releases/tag/{tag}` 取发布说明），信息不足时回退 GitHub API；冷启动与从后台返回时自动检查，关于页可手动检查
- 多语言：简体中文 / 繁體中文 / English / 日本語 + 跟随系统；切换后立即生效
- 设置：深色主题、语言、默认启动页、使用引导、触感、列数、行高、自动检查更新、加载大图、标题命名、按类型分目录、通知管理、R-18 / R-18G / AI、网页版浏览设置、清理缓存、AI 翻译
- 宽屏 / iPad：左侧 `PexiovNavigationRail`（展开 / 收起 / 顶栏模式）+ 内容避让
- 转场动效（原生 iOS 手感）：切 tab 底栏滑块与分页进度实时跟手 + `.snappy` 落位；卡片 → 详情 / 详情主图 → 看图使用 iOS 18+ 原生 zoom 转场（iOS 17 退回系统默认 push）；图片 0.2s 淡入、搜索/详情相关/画师/小说状态切换 0.2s 交叉淡入；所有动效可中断并尊重系统 Reduce Motion

## 版本规范

- 对外版本号使用独立 SemVer：`MAJOR.MINOR.PATCH`（例如 `2.1.0`）
- 构建号使用日期递增格式：`YYYYMMDD.N`（例如 `20261224.1`）
- 唯一来源：`Config/Version.xcconfig`，由 `project.yml` 注入 target 配置
- Git tag 使用 `v2.1.0`；预发布使用 `v2.2.0-beta.1`（更新检查只接受正式版数字 tag）
- 上游 Android 版本号只用于对照功能来源，不再作为 Pexiov iOS 的版本号

## 构建与测试

需要 Xcode（iOS 17.0+ SDK；已在 Xcode 27.3 / iOS 27.3 模拟器验证）。首次构建若提示缺少 Metal 工具链，先执行一次
`xcodebuild -downloadComponent MetalToolchain`。

```bash
# 如修改了 project.yml 或新增/删除文件，先重新生成工程（XcodeGen）
xcodegen generate

# 构建（模拟器保留 Xcode 默认模拟器签名以嵌入 Keychain 权限；真机目标示例为无签名构建）
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO

# XCTest 单测（在已安装 iOS Simulator 的 iPhone 17 上跑，共 78 条）
xcodebuild test -scheme Pexiov -destination 'platform=iOS Simulator,name=iPhone 17'

# 只跑纯逻辑核心库（macOS / 任意有 Swift 6 工具链的环境，共 211 条）
swift test --package-path Packages/PexiovCore
```

DEBUG 构建可用 `-pexiovInitialTab` / `-pexiovInitialRoute` / `-pexiovInitialQuery` 启动参数直达页面（UI 验收用，Release 不生效）；
`-pexiovInitialRoute pixivision:<特辑 id>` 直达 Pixivision 特辑正文页（`pixivision:12083`），配合 `-pexiovPixivisionBottom YES` 直接滚到底部「相关特辑」卡片区，用于特辑卡片 / 正文截图验收；
`-pexiovInitialRoute reader:<小说 id>` 直达阅读器，配合 `-pexiovReaderScroll YES` / `-pexiovReaderPaged YES` / `-pexiovReaderDark YES` / `-pexiovReaderTOC YES` / `-pexiovReaderSettings YES` / `-pexiovReaderPage <页码>` 做阅读器截图验收；
`-pexiovRecommendTab 0..2`、`-pexiovSearchType 0..2`、`-pexiovFeedOwner <uid>`、`-pexiovFeedTab 0..3`、`-pexiovFeedSheet YES` 用于推荐 / 搜索 / 动态页的三栏、分类与动态设置截图验收。

应用图标以文本形式保存在 `Pexiov/Resources/AppIcon-1024.png.base64`；Xcode 的 **Decode App Icon** 构建阶段会在编译前把它还原到
`Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`（生成的 PNG 不入库，已在 `.gitignore` 中忽略）。

> 模拟器构建请不要传 `CODE_SIGNING_ALLOWED=NO`：Xcode 的默认模拟器签名会把 `Config/Pexiov.entitlements`
>（`application-identifier` / `keychain-access-groups`）嵌入可执行文件；缺失时 Keychain 会返回
> `errSecMissingEntitlement (-34018)`，表现为登录成功后退出 App 再进就掉登录。真机签名/侧载安装包不受此限制。

## 许可

AGPL-3.0（与原项目一致），见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。NexioUI / SoftGlass 等上游设计参考各自的许可证归其作者所有。

差异与限制见 [DIFFERENCES.md](DIFFERENCES.md)。
