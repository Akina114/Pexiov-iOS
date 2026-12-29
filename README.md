<div align="center">
  <img src="assets/app-icon.png" alt="Pexiov app icon" width="128" height="128">

  <h1>Pexiov for iOS</h1>

  <p><strong>以 Swift 6 + SwiftUI 原生打造的第三方 pixiv 客户端</strong><br>零第三方依赖 · 直连官方 OAuth PKCE · 原生 Liquid Glass 与流畅动效</p>

  <p>
    <img alt="Platform" src="https://img.shields.io/badge/iOS-17.0%2B-111111?style=flat-square&logo=apple&logoColor=white">
    <img alt="Swift" src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white">
    <img alt="Version" src="https://img.shields.io/badge/version-2.3.0-0A84FF?style=flat-square">
    <img alt="Dependencies" src="https://img.shields.io/badge/dependencies-zero-34C759?style=flat-square">
    <img alt="License" src="https://img.shields.io/badge/license-AGPL--3.0-blue?style=flat-square">
  </p>

  <p>
    <a href="#界面预览">界面预览</a> ·
    <a href="#功能亮点">功能亮点</a> ·
    <a href="#技术栈">技术栈</a> ·
    <a href="#工程结构">工程结构</a> ·
    <a href="#构建与测试">构建与测试</a> ·
    <a href="#许可与致谢">许可与致谢</a>
  </p>
</div>

---

> [!NOTE]
> 本项目 fork 自 [Rinrroy/Pexiov](https://github.com/Rinrroy/Pexiov)（Android / Kotlin + Jetpack Compose），基于 **AGPL-3.0** 协议独立以 Swift 6 + SwiftUI 重写。
>
> 与 pixiv 官方无关；数据来自 pixiv 公开接口，登录走官方 OAuth PKCE，**不经过任何第三方服务器，不包含统计 SDK，不内置任何 API Key / Token**。AI Key 与登录令牌仅存于本机 Keychain，请遵守 pixiv 服务条款并控制请求频率。

## 界面预览

<table align="center">
  <tr>
    <td><img src="assets/screenshots/ranking-light.webp" width="220" alt="日排行（浅色）"></td>
    <td><img src="assets/screenshots/ranking-dark.webp" width="220" alt="日排行（深色）"></td>
    <td><img src="assets/screenshots/search.webp" width="220" alt="搜索结果"></td>
  </tr>
  <tr>
    <td align="center">排行 · 浅色</td>
    <td align="center">排行 · 深色</td>
    <td align="center">搜索</td>
  </tr>
  <tr>
    <td><img src="assets/screenshots/detail.webp" width="220" alt="作品详情"></td>
    <td><img src="assets/screenshots/pixivision.webp" width="220" alt="Pixivision 特辑"></td>
    <td><img src="assets/screenshots/novel-reader-light.webp" width="220" alt="小说阅读（日间纸面）"></td>
  </tr>
  <tr>
    <td align="center">作品详情</td>
    <td align="center">Pixivision 特辑</td>
    <td align="center">小说阅读 · 日间纸面</td>
  </tr>
</table>

<p align="center"><sub>截图采自 iPhone 17 模拟器（未登录态，原生 Liquid Glass 底栏；小说阅读器为日间纸面分页模式）。</sub></p>

## 功能亮点

### 浏览与发现
- **五大主标签页**：推荐 / 排行 / 动态 / 星标 / 我的，支持自定义默认启动页，各页独立保留顶栏滚动状态
- **推荐与特辑**：插画 / 漫画 / 小说三栏各自续页与下拉刷新，插画栏顶部内置 Pixivision 特辑轮播
- **多维排行**：日 / 周 / 月 / 原创切换，按天翻榜与日历选日期（Asia/Tokyo，上限 T-2），登录并开启开关后支持 R-18 排行
- **动态与关注**：关注者（插画·漫画 / 小说分段）与追更列表（本地追更 + pixiv 云端追更）、好P友、最新四栏（可按需隐藏），支持 1–4 列调节与画师关注 / 取关
- **FANBOX 原生入口**：首页关注 / 推荐、创作者与标签搜索、创作者主页（方案 / 推荐标签 / 最新·最早投稿分页）、投稿正文块与图片查看、我关注的 FANBOX 作者；`fanbox.cc` 链接直达原生页，订阅与外部链接交给浏览器
- **珍藏册与系列**：网页端收藏集按推荐标签筛选与翻页，漫画 / 小说系列目录追更与更新检查
- **灵活瀑布流与长按多选**：1–5 列可调（单列大卡 / 2–5 列真瀑布流），行高三档可调，卡片自带底部倒影玻璃模糊带与主色提亮；列表长按可多选收藏 / 取消收藏 / 批量下载

### 搜索与过滤
- **多类型检索**：支持插画·漫画 / 小说 / 用户，以及 PID 直开作品详情
- **标签语法与词条卡**：支持关键词与多个 `#标签` 组合筛选、热度 / 最新 / 最早排序、收藏数 / 浏览量 / 时间范围筛选、标签联想与热门标签墙；标签词条卡展示封面、译名、作品数、相关标签，并支持 AI 自动翻译摘要
- **推荐用户与本地屏蔽**：未搜索时展示推荐用户预览卡；支持作品 / 小说 / 画师 / 标签本地屏蔽及 R-18 / R-18G / AI 内容开关

### 看图、漫画与小说
- **作品详情与画师主页**：多页主图与缩略条、完整元数据与带译文标签胶囊、简介链接直开、系列连读、作者其他作品与相关推荐；画师页按「插画 / 小说」分段续页；插画与小说详情均可展开评论区
- **评论区**：只读分页、回复、贴纸与删除自己的评论，支持写评论 / 发贴纸（需应用内网页登录态）；详情内嵌评论区可默认折叠
- **全屏看图器**：每页独立双击 / 捏合缩放、左右翻页 / 竖读、缩略条跳页、单张 / 全部 / 指定页码下载
- **漫画 AI 翻译**：基于 **MangaInk** 本机字迹检测 + 视觉模型 + 原位嵌字，支持横竖排与异形气泡、3 路并发、漏字补译与按页缓存，随时切换原文 / 译文
- **沉浸式小说阅读器**：章节与目录、翻页 / 滚动模式、字号 / 行距 / 段距 / 字体 / 纸面与日夜模式、注音与着重号、断点续读；支持书签、原文 / 译文 / 双语对照与内嵌插画点击放大；支持 OpenAI 兼容接口（含 Ollama）的 AI 整篇翻译与单段重试

### 收藏、同步与下载
- **双向同步收藏**：未登录时记录本地星标；登录后点赞与云端双向同步，支持全量同步公开 / 私密快照，以及登录后自动将本地星标补存为私密收藏
- **完整收藏编辑器**：支持公开 / 私密切换、标签编辑与删除云端收藏；列表合并公开 / 私密快照与本地星标，支持按标签或未分类筛选；星标页支持「插画 / 小说」分段与小说喜欢 / 公开 / 私密收藏
- **下载队列与导出**：支持暂停 / 继续 / 单项与批量重试 / 重启续跑、失败页重新保存会重新排队、单项取消 / 移除记录；按类型分目录与按标题命名；反推原图保存至系统相册（`jpg` → `png` → `gif`），动图可另存 GIF，小说支持导出 `.txt`

### 原生体验与系统集成
- **首次使用引导**：语言选择（简 / 繁 / 英 / 日 / 跟随系统）、使用声明、主题模式（跟随系统 / 浅色 / 深色）、默认启动页、手势练习；升级老用户不强制重看
- **应用内网页登录态**：默认 `WKWebView` 登录并同步网页 Cookie 到 Keychain，供评论区、云端追更、R-18 同步等网页接口使用；另保留浏览器登录与 Refresh Token 登录回退
- **原生转场与动效**：底栏滑块随分页进度实时跟手并带 `.snappy` 落位；卡片 → 详情、主图 → 看图使用 iOS 18+ 原生 zoom 转场（iOS 17 退回默认 push）；完整尊重 Reduce Motion
- **iPad / 宽屏适配**：提供可展开 / 收起 / 顶栏模式的左侧 `PexiovNavigationRail`
- **通知、后台与更新**：分组通知开关、仅 Wi-Fi、夜间静默（23:00–07:00）、`BGAppRefreshTask` 后台刷新，以及优先读取 GitHub 发布页的自动更新检查

## 技术栈

**零第三方依赖**，全部基于 Apple 原生框架实现。

| 模块 | Android 原版 | Pexiov for iOS |
| --- | --- | --- |
| 语言与 UI | Kotlin + Jetpack Compose | Swift 6.0 + SwiftUI（Xcode 26+，iOS 17.0+） |
| 路由导航 | NavHost + NexioNavStack | `NavigationStack` + `AppRouter` |
| 状态管理 | Compose State / ViewModel | Combine `ObservableObject` + 局部 `@Observable` |
| 网络与解析 | OkHttp + Gson | `URLSession` + `Foundation` / `Codable` + `Network` |
| 本地配置 | SharedPreferences | `UserDefaults`（`PrefsKeys` → `SettingsStore`） |
| 安全存储 | Keystore / SecurePrefs | `Security` Keychain（令牌与 AI Key 仅存本机） |
| 登录认证 | WebView + PKCE | 应用内 `WKWebView` + PKCE（回调 `pixiv://`，Cookie 存 Keychain）；保留浏览器 / Refresh Token 回退 |
| 图片加载 | Coil | 自研 `ImageLoader`（带 `Referer` 的内存 + 磁盘缓存） |
| 主色提取 | Palette | 亮度量化直方图取主色 |
| 相册与文件 | MediaStore | `PHPhotoLibrary` + App 文件共享（小说 `.txt`） |
| 材质与动效 | NexioUI / SoftGlass / miuix | SwiftUI `Material` + Metal `Shaders.metal`；Dock 在 iOS 26+ 使用原生 Liquid Glass（`.glassEffect`） |

> 与 Android 原版的实现差异（材质取舍、登录方式、相册策略、瀑布流与节流策略等）详见 [DIFFERENCES.md](DIFFERENCES.md)。

## 工程结构

项目采用「**UI 应用层 + 纯 Swift 核心包**」双层架构：

```text
Pexiov-iOS/
├── project.yml                  # XcodeGen 工程描述（生成 Pexiov.xcodeproj）
├── Config/
│   ├── Version.xcconfig         # 唯一版本来源（SemVer + 日期构建号）
│   ├── Info.plist               # 应用配置
│   └── Pexiov.entitlements      # Keychain 访问组等权限
├── Pexiov/                      # SwiftUI 应用层
│   ├── App/                     # PexiovApp 入口与 RootView 路由宿主
│   ├── Screens/                 # 推荐、排行、动态、搜索、详情、看图、小说、设置等页面
│   ├── Components/              # 玻璃材质、底栏/侧栏、瀑布流、卡片、倒影、Ugoira 播放器
│   ├── Services/                # 认证、网络仓储、图片缓存、下载队列、AI/漫画翻译、通知与后台刷新
│   ├── Theme/                   # 配色、字体、Haptics、SVG 路径与转场
│   └── Resources/               # Assets.xcassets、AppIcon base64、Shaders.metal
├── Packages/PexiovCore/         # 纯 Swift 核心库（无 UIKit 依赖，支持 macOS 单测）
│   ├── Sources/PexiovCore/      # 模型、URL/解析器、搜索规则、原图推导、小说排版、
│   │                            # AuthCore、AiCore、MangaInk、Pixivision、I18n / Localizable.xcstrings 等
│   └── Tests/PexiovCoreTests/   # Swift Testing 单元测试
└── PexiovTests/                 # XCTest 单元测试（iOS 模拟器）
```

## 构建与测试

环境要求：**Xcode（iOS 17.0+ SDK）**，首次构建若提示缺少 Metal 工具链，请先执行：

```bash
xcodebuild -downloadComponent MetalToolchain
```

### 常用命令

```bash
# 1. 若修改了 project.yml 或增删源码文件，重新生成工程（需安装 XcodeGen）
xcodegen generate

# 2. 构建模拟器版本（保留默认模拟器签名以启用 Keychain）
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build

# 3. 无签名构建真机版本示例
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO

# 4. 运行核心库单元测试（Swift Testing，无需 Xcode）
swift test --package-path Packages/PexiovCore

# 5. 运行应用层单元测试（XCTest，iOS 模拟器）
xcodebuild test -scheme Pexiov -destination 'platform=iOS Simulator,name=iPhone 17'
```

多语言维护：编辑 `Packages/PexiovCore/Sources/PexiovCore/Resources/Localizable.xcstrings` 后执行 `python3 scripts/gen_l10n.py` 重新生成 `L10n.swift`；`python3 scripts/gen_l10n.py --check` 可用于 CI 校验生成文件是否同步。

> [!TIP]
> **模拟器构建请勿传 `CODE_SIGNING_ALLOWED=NO`。** 默认模拟器签名会把 [Config/Pexiov.entitlements](Config/Pexiov.entitlements) 嵌入可执行文件；缺失时 Keychain 会返回 `errSecMissingEntitlement (-34018)`，导致登录后重启 App 掉登录。真机签名 / 侧载不受此限制。

App 图标以文本形式保存在 `Pexiov/Resources/AppIcon-1024.png.base64`，编译前由 **Decode App Icon** 构建阶段自动解码为 `AppIcon.appiconset/AppIcon-1024.png`（生成产物已加入 `.gitignore`）。

<details>
<summary><strong>DEBUG 启动参数（UI 截图与调试验收用，Release 不生效）</strong></summary>

| 参数 | 说明 |
| --- | --- |
| `-pexiovInitialTab` | 启动直达主 tab（如 `1..3`） |
| `-pexiovInitialRoute` | 直达二级页面，如 `search`、`about`、`ai`、`login`、`user:<uid>`、`detail:<pid>`、`novel:<id>`、`pixivision:<id>`、`reader:<id>`、`viewer:<pid>` |
| `-pexiovInitialQuery` | 配合搜索页预设查询词 |
| `-pexiovRecommendTab 0..2` | 推荐页默认切换至插画 / 漫画 / 小说 |
| `-pexiovSearchType 0..2` | 搜索页默认分类 |
| `-pexiovFeedOwner <uid>` / `-pexiovFeedTab 0..3` / `-pexiovFeedSheet YES` | 动态页指定作者、标签与设置面板 |
| `-pexiovPixivisionBottom YES` | 配合 `pixivision:<id>` 直接滚至底部「相关特辑」 |
| `-pexiovReaderScroll YES` / `-pexiovReaderPaged YES` / `-pexiovReaderDark YES` / `-pexiovReaderPage <页码>` | 配合 `reader:<id>` 直达对应阅读器状态 |

</details>

## 版本规范

| 项目 | 规则 | 示例 |
| --- | --- | --- |
| 营销版本号 | 独立 SemVer（`MAJOR.MINOR.PATCH`） | `2.3.0` |
| 构建号 | 日期递增（`YYYYMMDD.N`） | `20261227.1` |
| Git Tag | 正式版 `vMAJOR.MINOR.PATCH`，预发布可带后缀 | `v2.3.0` / `v2.4.0-beta.1` |
| 唯一来源 | [Config/Version.xcconfig](Config/Version.xcconfig)（由 `project.yml` 注入） | — |

> 更新检查仅接受正式版数字 tag；上游 Android 版本号仅作功能来源对照。

## 许可与致谢

- **开源协议**：本项目沿用 [AGPL-3.0](LICENSE) 许可证；完整版权与归属声明见 [NOTICE](NOTICE)。再分发或修改本项目时，请保留上游归属、LICENSE 与 NOTICE，并按 AGPL-3.0 要求提供对应源码。
- **上游项目**：[Rinrroy/Pexiov](https://github.com/Rinrroy/Pexiov)（Android，Copyright © Rinrroy and contributors）
- **设计参考与致谢**：
  - [NexioUI](https://github.com/HaoZai000/NexioUI)
  - [SoftGlass](https://github.com/HaoZai000/SoftGlass)
  - miuix 及其他致谢见应用内「关于」页与上游 README
  - 应用图标沿用上游设计（Alittlejelly）
- **商标声明**：`"pixiv"` 为其各自所有者的商标；本项目非 pixiv 或上游作者的官方 iOS 客户端。
