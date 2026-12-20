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
                          ImageLoader / Favorites / SearchHistory / SearchSession /
                          AiSettings / AiTranslator / ImageSaver / NovelSaver / ViewModels
  Components/             玻璃与控件、顶栏、底栏、侧栏、卡片、倒影玻璃、瀑布流、日历
  Screens/                Recommend / Ranking / Search / Detail / ImageViewer / User /
                          Novel / Ai / Login / About / Settings / MainContainer
  Resources/              Assets.xcassets（AccentColor；AppIcon PNG 由 base64 在构建时还原）、
                          AppIcon-1024.png.base64、Shaders.metal
Packages/PexiovCore/      纯 Swift 核心库（不依赖 UIKit，可 macOS 单测）
  Sources/PexiovCore/     Models / PixivUrls / PixivParsers / SearchRules /
                          PixivOriginal / NovelParsers / AiCore / AuthCore / ErrorText
PexiovTests/              XCTest 单元测试（对照原项目 app/src/test）
```

`Packages/PexiovCore/Tests/PexiovCoreTests` 是与 `PexiovTests` 等价的 Swift Testing 套件，方便在只有
CommandLineTools 的环境里用 `swift test` 直接跑（没有 XCTest.framework 时）。

## 功能

- 首页推荐：登录后 `v1/illust/recommended`，上滑触底按 `next_url` 续页（去重追加、序号续编），下拉刷新
- 排行：日 / 周 / 月 / 原创，按天翻榜 + 日历选日期（Asia/Tokyo，上限 T-2）；R-18 排行（登录 + 设置开关后可见，四档可切、可翻日期）
- 排列可调：1~5 列（单列大卡 / 2–5 列非对称瀑布流，高度按原始宽高比）；行高紧凑 / 标准 / 宽松
- 网格卡片：完整封面 + 底部倒影玻璃模糊带（标题 / 作者 / 收藏数 / 名次）+ 加载中灰卡脉冲 + 资源齐后整体淡入
- 搜索：作品 / 画师 / 小说；热度 / 最新排序（非会员热度前 30，会员可翻页）；筛选面板（最低收藏 6 档 + 最低浏览量 5 档）；搜索历史单条删除；PID 直开详情；推荐标签四列纵向不对称（sticky）
- 作品详情 + 全屏看图（双击 / 捏合 / 平移）+ 相关推荐多级返回
- 漫画多页阅读：详情缩略条切页、全屏左右翻页 / 竖读、页码角标、保存当前 / 全部
- 星标：本地收藏 + 登录后账号收藏合并（bookmark add/delete、public 收藏拉取）
- 原图保存：`PixivOriginal.candidates` 反推 `img-original`，jpg → png → gif 依次尝试，命中即停
- 小说：搜索 / 阅读 / 保存 txt；AI 整篇翻译（OpenAI 兼容 `/v1/chat/completions`，分批并发 3、缓存、进度条，Key 只存 Keychain）
- 画师主页：资料卡 + 作品流（两列真瀑布流，无行尾空白）+ 关注 / 取关（`v1/user/follow/add|delete|detail`）
- 登录：pixiv OAuth PKCE（`ASWebAuthenticationSession`）+ refresh_token 续期；退出登录
- 设置：列数、行高、R18、触感、加载大图、深色主题、阅读方向、AI 设置、关于
- 宽屏 / iPad：左侧 `PexiovNavigationRail`（展开 / 收起 / 顶栏模式）+ 内容避让
- 转场动效（原生 iOS 手感）：切 tab 底栏滑块与分页进度实时跟手 + `.snappy` 落位；卡片 → 详情 / 详情主图 → 看图使用 iOS 18+ 原生 zoom 转场（iOS 17 退回系统默认 push）；图片 0.2s 淡入、搜索/详情相关/画师/小说状态切换 0.2s 交叉淡入；所有动效可中断并尊重系统 Reduce Motion

## 构建与测试

需要 Xcode（iOS 17.0+ SDK；已在 Xcode 27.3 / iOS 27.3 模拟器验证）。首次构建若提示缺少 Metal 工具链，先执行一次
`xcodebuild -downloadComponent MetalToolchain`。

```bash
# 如修改了 project.yml 或新增/删除文件，先重新生成工程（XcodeGen）
xcodegen generate

# 构建（模拟器保留 Xcode 默认模拟器签名以嵌入 Keychain 权限；真机目标示例为无签名构建）
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build
xcodebuild -scheme Pexiov -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO

# XCTest 单测（在已安装 iOS Simulator 的 iPhone 17 上跑，共 63 条）
xcodebuild test -scheme Pexiov -destination 'platform=iOS Simulator,name=iPhone 17'

# 只跑纯逻辑核心库（macOS / 任意有 Swift 6 工具链的环境）
swift test --package-path Packages/PexiovCore
```

DEBUG 构建可用 `-pexiovInitialTab` / `-pexiovInitialRoute` / `-pexiovInitialQuery` 启动参数直达页面（UI 验收用，Release 不生效）。

应用图标以文本形式保存在 `Pexiov/Resources/AppIcon-1024.png.base64`；Xcode 的 **Decode App Icon** 构建阶段会在编译前把它还原到
`Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`（生成的 PNG 不入库，已在 `.gitignore` 中忽略）。

> 模拟器构建请不要传 `CODE_SIGNING_ALLOWED=NO`：Xcode 的默认模拟器签名会把 `Config/Pexiov.entitlements`
>（`application-identifier` / `keychain-access-groups`）嵌入可执行文件；缺失时 Keychain 会返回
> `errSecMissingEntitlement (-34018)`，表现为登录成功后退出 App 再进就掉登录。真机签名/侧载安装包不受此限制。

## 许可

AGPL-3.0（与原项目一致），见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。NexioUI / SoftGlass 等上游设计参考各自的许可证归其作者所有。

差异与限制见 [DIFFERENCES.md](DIFFERENCES.md)。
