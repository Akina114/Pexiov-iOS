# 差异清单（iOS vs Android 原版）

本清单记录 iOS 复刻版与 Android 原版无法 100% 一致、或做了替代实现的地方。
Pexiov iOS 使用独立 SemVer 版本号（当前 `2.3.1`）和日期构建号（`YYYYMMDD.N`），不再跟随上游 Android 版本号；下文出现的上游版本仅表示功能参考来源。

## 构建 / 验证环境
- 已在 Xcode 27.3 + iOS 27.3 模拟器（iPhone 17）完成验收：
  - `xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build`：BUILD SUCCEEDED
  - `xcodebuild -scheme Pexiov -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO`：BUILD SUCCEEDED
  - `xcodebuild test`（iPhone 17 模拟器）：XCTest 105 条全部通过（含 `ServiceStateMachineTests` 的令牌续期/切号竞态、网页 Cookie 与 CSRF 重试、收藏同步失败与切号任务隔离状态机测试）
  - `swift test --package-path Packages/PexiovCore`：266 条通过（39 suites，含 FANBOX / 评论 / 关注状态 / 收藏 URL / 节流合并 / String Catalog 校验等测试）
  - `Shaders.metal` 经 Metal Toolchain 编译进 `default.metallib` 成功
- 模拟器冒烟截图对照：排行页（含倒影玻璃卡片 / 热门标签）、搜索标签墙与结果页、作品详情、全屏看图、画师页、小说阅读页、AI 翻译设置、关于页、设置页、星标空态、深色排行页，以及 FANBOX 首页 / 搜索 / 标签 / 创作者 / 投稿页与小说阅读器页。
- 详情页主图在本机网络下需 ~17s 下载（master1200 约 1.7MB），属于网络耗时；卡片与搜索缩略图正常。
- 平板宽屏（iPad 侧栏 / 避让）代码已实现 `PexiovNavigationRail` 与宽屏布局，但本轮暂不继续适配与截图验收。
- DEBUG 构建支持启动参数直达页面（验收用）：`-pexiovInitialTab 1..3`、`-pexiovInitialRoute search|about|ai|settings|account|following|login|user:<uid>|detail:<pid>|novel:<id>|reader:<id>|pixivision:<id>|viewer:<pid>|fanbox|fanboxsearch:<q>|fanboxcreator:<id>|fanboxtag:<tag>|fanboxpost:<id>|fanboxfollowing`、`-pexiovInitialQuery <词>`。

## 登录
- Android 是内嵌 WebView 截获 `pixiv://` 回调里的 `code`；iOS 默认同样在应用内 `WKWebView` 打开登录页并截获 `pixiv://` 回调，成功后同步网页 Cookie 到 Keychain（`PixivWebSession`）。
- 另保留「浏览器登录」（`ASWebAuthenticationSession`）与「Refresh Token 登录」回退；Cookie 过期时公开网页接口会自动去掉旧 Cookie 重试，R-18 / 评论 / 云端追更等需登录态网页接口仍要求有效网页登录。
- 令牌存储：Android 放 SharedPreferences；iOS 把 access / refresh / expires_at 放 Keychain（更安全），用户资料放 UserDefaults。
- OAuth refresh 返回 `invalid_grant`（refresh token 失效）时自动清理本地登录态并回到登录提示；推荐 / app-api 取不到可用 token 时不再静默返回空列表，而是提示「登录已失效，请重新登录」或「无法验证登录状态，请检查网络或重新登录」。

## 玻璃与材质
- 四档材质选择（应用材质效果）与「渐进模糊样式」选择均已按需求取消：其他玻璃控件固定使用柔光观感（`ultraThinMaterial` + 高光描边），顶栏渐进模糊固定单档；
  **Dock 栏在 iOS 26+ 直接使用原生 Liquid Glass**：`glassEffect(.regular, in: Capsule)` 胶囊底 + `glassEffect(.regular.interactive(), in: Capsule)` 选中滑块；
  iOS 17–25 退回 `ultraThinMaterial` 胶囊与白色半透明滑块。
- Dock 仍保留原版的 0.84 宽度居中胶囊、拖动跟手位移、按压放大（tab 1.2x / 条体 16pt）与 `jellyStretch` Metal 果冻回弹。
- `PexiovNavigationRail` 的侧栏 ↔ 顶栏胶囊 morph 转场未做，只保留展开 / 收起 + 「顶栏模式」切换及持久化。

## 图片 / 卡片
- 卡片倒影：按原版参数（5×5 mesh、96px、饱和度 ×1.5、两层 30% 黑、三遍半径 8 盒式模糊、2/3 处 DST_IN 渐变）逐项移植，
  但 mesh 扭曲用软件双线性反解实现（非 Skia `drawBitmapMesh`），边缘采样可能有像素级差别。
- 主色：Android 用 `androidx.palette.Palette` 的 DominantColor；iOS 用 5-bit 量化直方图取最大桶再压暗 48%，颜色可能略有偏差。
- 图片缓存：自写 `ImageLoader`（NSCache + 磁盘 + URLCache）；卡片两段加载（64px 预览 → 512px 完整）与淡入动画保留。
- 图标：NexioIcons 换成 SF Symbols（近似映射），如设置图标为 `gearshape.fill`、星标 heart。

## 保存
- 原图保存到系统相册（`PHPhotoLibrary`，addOnly 权限），**不创建 `NexioPixiv` 自定义相册**（addOnly 权限无法建相册），
  文案改为「已保存 N 张原图到相册」。文件名保持 `pixiv_{id}_p{index}.{ext}`。
- 小说保存为 txt：写到 App 的 `Documents/NexioPixiv/`（通过 Info.plist 的 `UIFileSharingEnabled` 在「文件」App 的「我的 iPhone › Pexiov」可见），
  而不是 Android 的 `Download/NexioPixiv`。

## 界面细节
- 页面栈转场：使用 `NavigationStack` + iOS 18+ 原生 zoom 转场（卡片 → 详情、详情主图 → 看图，sourceID 按来源上下文 + 作品 id 防重名）；
  iOS 17 退回系统默认 push/pop。未复刻 NexioNavStack 的自定义/预测性返回转场与底图视差。
- 切 tab：自绘水平分页的原生 paging 拖动时，底栏液态玻璃滑块随分页进度实时跟手；底栏点击 / 拖动松手统一用 `.snappy(0.34, extraBounce: 0.04)` 落位；
  仅在落位时给一次 selection 触感。开启 Reduce Motion 时降级为短淡入 / 无缩放形变。
- 图片与内容加载：`RemoteImage` 内存缓存命中同步直出，否则 0.2s 淡入；搜索阶段切换、详情相关推荐、画师作品、小说正文加载完成用 0.2s 交叉淡入。
- 画师主页作品区：Android 原版固定「每两个一行」的两列行布局，左右卡片高度不一致时较短卡片下方会留下大块空白；
  iOS 改为两列真瀑布流（`MasonryGrid` 最短列优先、卡片间距 10pt），消除行尾空缺，列数、宽度与卡片样式不变。
- 搜索页标签墙：为提升可读性，单卡放大为 3 列 × 3 行（9 个标签，标题 12pt / 收藏数 10pt），替代原版 4 列 × 2 行的 8 个标签；
  同时将 `TagTile` 缩略图约束并裁切在卡片 frame 内，修复图片溢出导致的「热门标签」标题与上下行标签重叠。
- 标签封面补全只处理当前类型，低并发（2 路）；点标签开始搜索时取消补全，标签词条卡不再为封面额外搜索。
  全应用请求统一经 `RequestThrottle` 节流：pixiv 接口 2 路并发 + 每 250ms 至多发起一次（OAuth 登录 / 续期走独立
  `.pixivAuth` 通道，不被业务接口的 429 冷却阻塞），图片 6 路，AI 翻译 3 路；
  429 时优先按 `Retry-After`、否则指数退避（2 秒起、上限 20 秒）并把整条通道一起冷却后再重试（接口/图片最多 2 次、AI 1 次），
  相同 GET 的在途请求合并为一次、最后一个等待者取消时取消底层请求。图片磁盘缓存统一由 `DiskImageCache`
  （Caches/PexiovImages，上限 256MB）管理，不再叠加 `URLCache`；原图下载与保存走流式临时文件落盘，不把整图读入内存。
  收藏快照（本地星标 / 公开与私密快照 / 待补存列表）从 `UserDefaults` 迁出到 `Application Support/PexiovFavorites/`
  下的 JSON 文件，启动时自动平滑迁移，仅在新文件写入成功后清理旧键。
- 加载优化：标签墙先立即显示固定种子再替换为 trending，封面逐张回填；会员状态 60 秒内复用、网页预热最多等 700ms、标签词条 10 分钟内存缓存。
- 搜索页：顶栏（搜索框 / 类型 / 排序筛选）固定在上方，内容在下方滚动（热门标签仍整块 sticky 在列表顶部）；
  Android 是内容从玻璃顶栏下方穿过并由 ProgressiveBlurTopBar 实时模糊。
- 主页五个 tab 已改为 edge-to-edge：滚动内容会滑到状态栏与顶栏下方，`MainTopBar` 的大标题随滚动折叠、切换为居中紧凑标题，
  模糊层（`ultraThinMaterial` + 渐变遮罩 + 表面色轻染）覆盖状态栏 + 顶栏区域实时模糊。二级页（详情 / 小说 / 画师 / AI）
  仍限制在安全区内滚动，顶栏折叠与模糊只作用于状态栏以下区域。
- 日历弹层用系统 `.sheet`（50% detent + ultraThinMaterial 背景），选项行高与按钮布局按原版数值迁移。
- 原版「莫奈取色」已按需改为三态主题模式（设置 → 外观首行 / 引导页可选）：跟随系统 / 浅色 / 深色，默认跟随系统，通过 `preferredColorScheme` 联动语板、状态栏与系统材质；不实现壁纸动态取色。
- 多语言：简体中文 / 繁體中文 / English / 日本語 + 跟随系统（默认跟随系统）；基于 Apple String Catalog（`Localizable.xcstrings` + `InfoPlist.xcstrings`）与语义化强类型符号 `L10n`，支持应用内即时热切换与原生 CLDR 复数，不支持的系统语言统一回落简体中文。`L10n.swift` 由 `python3 scripts/gen_l10n.py` 从 `Localizable.xcstrings` 生成，`--check` 可校验同步。
- 标签词条卡 / 详情页标签胶囊与译文 / 圆形关注按钮 / 简介链接可点击按上游 1.6.116 移植；详情信息卡改为默认展开、去掉「展开 / 收起」交互；短文本与小说翻译按「官方译文（若提供）→ Google 翻译 → AI 兜底」顺序，失败不缓存，标签摘要按「语言 + 原文」摘要缓存在 UserDefaults（最多 300 条）。
- Pixivision 特辑正文：把 `_feature-article-body__pixiv_illust` 作品块解析成结构化 `ArticleWork` 卡片（完整插画 + 标题 + 画师），不再拆成标题/画师链接卡与孤立的 `by` 文本；每张作品卡左上角带收藏爱心（复用 `FavoriteBadge`，登录后与 pixiv 云端双向同步，未登录只写本地；特辑精简作品会异步补全分级/标签/尺寸）；正文跳过与封面重复的 `article_thumbnail` eyecatch，过滤末尾的 pixiv 注册推广块，并在 `_related-articles` 前截断，相关特辑改为解析成底部「相关特辑」横向卡片区（最多 12 条）；封面改为与首页特辑轮播一致的 16:9，正文图片/链接/引用/原文入口统一 20 圆角卡片表面；顶栏分享按钮改为玻璃 Menu（分享 / 复制链接 / 在浏览器打开），弹窗材质与其它二级页菜单一致。
- 收藏同步口径：爱心在已登录时代表 pixiv 收藏 — 加收藏先写本地再同步（云端无收藏则建私密收藏，已有公开/私密收藏则保持原样和标签）；取消收藏先删 pixiv 收藏、确认后清本地/公开/私密快照，失败保留本地并提示；收藏编辑器提交公开/私密/标签/删除后同步更新本地爱心与公开 / 私密快照；「我的 → 账号」提供「同步公开收藏」「同步私密收藏」两个全量分页拉取动作（失败不发布部分结果，公开 / 私密快照按账号落本地；本地列表合并公开快照 + 私密快照 + 本地星标）；未登录时加的本地星标记为待同步，登录/启动时若「登录后自动同步本地星标」开启（默认开）则逐个补存为 pixiv 私密收藏（云端已有收藏/标签保持原样，失败保留待同步下次重试；关闭开关则只留本地）；旧版本升级时现有本地星标会先视为待同步并逐个核对云端。
- 筛选弹层、日期弹层的玻璃质感是系统 sheet 材质，不是原版 `BlurBottomSheet` 的全屏模糊采样。
- 全屏看图：竖读用 `ScrollView` + `.scrollPosition`，侧翻用分页 `ScrollView`（`.scrollTargetBehavior(.paging)`）；
  手势复刻了双击 1x↔2.5x、捏合 1–6x、放大后拖动、单击切顶栏，未实现 Android 的越界回弹细节。
- 小说页复制 / 保存结果用自绘 Toast 替代 Android `Toast`。
- 官方风格改版按上游 1.6.122 起步，并继续对齐到 1.6.135：推荐三栏、动态四栏（含动态设置）、搜索「插画·漫画 / 小说 / 用户」、推荐用户卡、画师主页改为「插画 / 小说」分段续页、标签封面热门第一 + R-18 过滤。差异：动态设置仍从动态页齿轮进入。
- 动态「关注者」拆为「插画·漫画 / 小说」二级分段，并接入 pixiv 云端追更（`watchlist`，需网页登录 Cookie）；「追更列表」底部同时展示本地追更与云端追更区块。小说搜索接入排序 / 时间范围 / 关键词同义词 / 首屏重试 / 续页（仅未实现借号热度）。
- 评论区：插画与小说详情内嵌可折叠评论区（默认折叠可设置），完整评论页支持只读分页、回复、贴纸、删除自己的评论；写 / 贴纸 / 删除依赖网页登录 Cookie，匿名可只读。未登录去写时引导应用内网页登录。
- FANBOX：原生首页（关注 / 推荐）、搜索（创作者 / 标签）、创作者主页（资料 / 方案 / 推荐标签 / 最新·最早分页）、标签页、投稿详情（正文块 / 图片 / 文件 / 引用 / 上一篇下一篇）与我关注的作者页；`fanbox.cc` 链接在 `AppRouter.openLink` 直入原生页，方案 / 订阅 / 外部链接 / 文件继续交系统浏览器。FANBOX 公开接口匿名读取，关注作者通过 pixiv 关注列表 + `creator.listByIds` 推导（官网匿名关注接口 401）；FANBOX 图片统一带 `Referer: https://www.fanbox.cc/`。
- 长按多选：排行 / 推荐 / 搜索插画列表 / 画师插画区 / 星标插画区 / 动态（含单列 FeedCard 与瀑布流）支持长按进入多选，顶栏全选、底部收藏 / 取消收藏 / 下载；星标页小说分段支持本地喜欢与云端「喜欢 / 公开 / 私密」分页。
- 下载队列修复：失败页重新保存会清失败标记重新排队，单项可取消活动下载 / 移除等待页 / 移除记录；相关推荐失败自动重试一次并提供重试入口，续页失败保留队首来源与展开状态。本地文件保存按页号命名，不需要照搬 Android 媒体库的失败页占位策略。
- 小型补丁：动图可另存 GIF；漫画详情提供翻译入口；R-18 排行被过滤为空时提供去设置入口；详情顶栏有搜索按钮；屏蔽管理支持手动添加屏蔽标签。
- 功能日志仅本地录制（Application Support，不含 Token / Cookie / Key / 正文），不接入反馈服务器、不上传。
- 小说阅读器按上游核心三项继续对齐：章节 / 目录、左右翻页与上下滚动、排版与纸面、注音 / 着重号、内链外链、阅读进度 + 书签 + 双语对照 + 内嵌插画放大。差异：
  - 书签为本地持久化（每本上限 80 条，同 block 替换），支持添加 / 移除本页书签 / 跳转 / 删除；不依赖账号同步。
  - 译文显示模式持久化为「只看原文 / 只看译文 / 双语对照」；双语按段落块原文 + 译文配对（非逐句配对），翻译仍走官方译文（若提供）→ Google → AI 兜底。
  - 内嵌插画解析 `textEmbeddedImages` 与 `illusts`，正文以图片附件排版并点击进入全屏看图器；`[pixivimage]` 多页仅自动补全第 1 页，其余保留占位。未实现翻页动画与系列卡。
  - iOS 不拦截系统音量键，因此没有「音量键翻页」。
  - 分页用 CoreText `CTFramesetter` 逐页切分；注音与着重号用「上方小字 + 下方正文」的附件图渲染（TextKit 不绘制 `CTRubyAnnotation`），选择 / 复制时附件会作为对象替换符。
  - 已补工具栏「翻页方式」菜单与阅读设置里的左右翻页 / 上下滚动选择；滚动模式进度、滑块、上下段跳转、长段落断点按页内偏移恢复；目录支持 `【第X章】` 标题并按当前 block 高亮；日夜按钮在深色应用下也能切到浅色纸面；滚动模式只构建滚动文本，不再额外分页。
  - 小说正文：网页详情对 R-18 小说返回 `content: null` 时，登录态下改走 `app-api /webview/v2/novel` 提取 `novel: {...}` 补正文；未登录仍只能看网页可读小说。
- 关于页流光背景是时间驱动的模糊色团近似（非 NexioUI BgEffectBackground 同款着色器）。
- 宽屏判定：`宽度 >= 600` 视为平板；竖屏宽屏恒为折叠轨，横屏按展开状态避让内容（对齐原版口径）。

## 功能口径（与 Android 原版保持一致，未改动）
- 漫画 AI 翻译按上游 1.6.107 口径移植：`MangaInk` 本机字迹检测与清字、`MangaTextLayout` 均衡排版、译文框吸附对齐 / 冲突回退、补译漏字、3 路并发（Ollama 串行）与按页进度缓存。
- GitHub 更新检查：优先 `/releases/latest` 跳转取 tag 与 `/releases/tag/{tag}` 页面说明，信息不足时回退 API；冷启动与从后台返回时检查。
- `next_url` 白名单前缀、非会员热度搜索前 30 且后续页返回 nil、搜索筛选翻页预算 1..10 与 20 条末页判定、
  R18 需登录 + 设置开启、AI Key 只进 Keychain、无日志输出 Key/Token、所有请求带 Referer。
- ATS：保留 `NSAllowsArbitraryLoads = true`。原因是 AI 翻译支持用户自定义任意 OpenAI 兼容端点与局域网
  Ollama（含公网 HTTP 自建服务 / 明文局域网地址）；若收紧为 `NSAllowsLocalNetworking` 会直接破坏这类自建配置。
  风险：明文 HTTP 端点上的请求与 WebSocket/网页内容可能被中间人窃听，公共网络下应使用 HTTPS；后续若产品放弃支持
  公网 HTTP 自建端点，可再收敛该项。

## 底部安全区 / 留白
- 主页五个 tab 用自绘水平分页（`ScrollView(.paging)` + `scrollPosition(id:)` + 五页 `HStack`）替代系统 `TabView(.page)`：
  系统分页容器会把页内容裁剪在底部安全区之上，导致底栏（Dock）下方露出约 34pt 空白；自绘分页铺满整屏，内容顶/底都 edge-to-edge，
  卡片可以滑到底栏和 home indicator 手势条后方，和原版观感一致。
- 底栏固定在 `safeBottom + 8pt` 上方；列表底部留白为 `56 + 8 + safeBottom + 12`（自绘分页下 ScrollView 不再带自动底部 inset）。
- 列表末尾最后一张卡片距底栏约 12pt；详情 / 小说 / 画师 / AI / 关于页尾部去掉了重复的 `safeBottom` 占位。
