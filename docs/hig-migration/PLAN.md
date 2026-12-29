# Pexiov iOS · HIG 原生化改造计划

> 目标：在不改动数据 / 服务层（`PexiovCore`、`Pexiov/Services`）的前提下，把自绘 UI 逐步替换为系统 SwiftUI 组件，遵循 [Apple HIG · Layout](https://developer.apple.com/cn/design/human-interface-guidelines/layout)，并保留「经典风格」可切换。
>
> 状态：草案 · 2026-12-29

## 1. 背景与现状

项目已是 100% Swift 6 + SwiftUI，但 UI 外壳与控件大量照搬 Android 原版（Nexio 设计）：

| 问题 | 现状 | 位置 |
|---|---|---|
| 不支持 Dynamic Type | 512 处 `.font(.system(size:))`，0 处语义字体 | `Theme/Theme.swift` · `NexioTextStyle` / `NexioText` |
| 自绘导航栏 | 全局 `.toolbar(.hidden, for: .navigationBar)` | `App/PexiovApp.swift`、`Components/TopBars.swift` |
| 自绘 Tab 栏 | 悬浮胶囊 Dock + Metal 果冻 + 横向分页切 tab | `Components/PexiovBottomBar.swift`、`Screens/MainContainer.swift` |
| 硬编码布局 | 顶栏 120 / 56、底栏 56 + 手算安全区 | `Theme/Theme.swift` · `PexiovLayout` / `PexiovMetrics` |
| 自绘设置控件 | `SettingsGroup` / `ArrowRow` / `SwitchRow` / `NexioSegmentedControl` / `NexioTextField` | `Components/Controls.swift` |
| 自绘弹窗 / Toast | `OverlayDialog` / `ToastBanner` | `Components/Controls.swift` |
| iPad 自绘侧栏 | 按屏宽判定 `isWide` | `Components/PexiovNavigationRail.swift` |
| 卡片文字带固定高 | 倒影带 76 / 48pt，CPU 网格扭曲 + 模糊 | `Components/IllustTile.swift`、`IllustReflection.swift` |

## 2. 原则

1. **分层替换**：外壳 / 通用控件 → 系统组件；内容展示层保留品牌特色，仅补齐无障碍与自适应。
2. **双风格并存**：新增 `SettingsStore.uiStyle: .classic | .native`，涉及观感大改的阶段（P3、P4）通过开关切换，便于对比与回退。
3. **不动数据层**：ViewModel / Service 接口保持不变。
4. **iOS 17 兼容**：iOS 26+ 用 Liquid Glass 原生行为，iOS 17–25 用系统默认材质；iOS 18+ API 加 `if #available` 兜底。
5. **每阶段可独立合并**：构建、测试、截图验收通过即可发版。

## 3. 分阶段计划

### P0 · 准备（0.5 天）
- [ ] 新增 `UIStyle` 枚举与 `SettingsStore.uiStyle`（默认 `.classic`），设置 → 外观中增加「界面风格」。
- [ ] 截图基线：现有各主页面 × 浅/深色 × 默认字号/AX5 字号，存 `docs/hig-migration/screenshots/before/`。

### P1 · Dynamic Type（1–2 天）· 观感变化：小
- [ ] `NexioTextStyle` 映射到语义字体：title1→`.title`、title2→`.title2`、headline1→`.title3`、headline2→`.headline`、body1→`.body`、body2→`.subheadline`、footnote1→`.footnote`、footnote2→`.caption2`（权重保持）。
- [ ] `NexioText` 改用 `Font.TextStyle` + `@ScaledMetric` 计算行距。
- [ ] 批量替换 `.font(.system(size: N))` → 语义字体或 `@ScaledMetric`；图标尺寸用 `.imageScale` / `@ScaledMetric`。
- [ ] 固定高度容器（倒影带、行高、按钮）改为最小高度 + 自适应。
- [ ] 必要处设置 `.dynamicTypeSize(...DynamicTypeSize.accessibility3)` 上限。
- 验收：AX5 字号下无截断重叠的关键文字；默认字号截图与基线差异极小。

### P2 · 系统控件替换（2–3 天）· 观感变化：中
- [ ] 设置 / 账号 / AI / 关于 / 屏蔽等页改为 `Form` / `List(.insetGrouped)`：`ArrowRow`→`NavigationLink`、`SwitchRow`→`Toggle`、`MenuRow`→`Picker(.menu)`、`NexioSegmentedControl`→`Picker(.segmented)`、`NexioTextField`→`TextField` + `.textFieldStyle`。
- [ ] `OverlayDialog` → `.alert` / `.confirmationDialog`；`ToastBanner` 保留但改用系统材质并加 VoiceOver 播报（`AccessibilityNotification.Announcement`）。
- [ ] 长按菜单统一为 `.contextMenu(menuItems:preview:)`。
- [ ] 加载占位改用 `.redacted(reason: .placeholder)`。
- 验收：设置流程全部可用；VoiceOver 可完整操作设置页。

### P3 · 导航外壳（3–5 天）· 观感变化：大 · 受 `uiStyle` 开关控制
- [ ] `.native` 下恢复系统导航栏：`.navigationTitle` + `.navigationBarTitleDisplayMode(.large)` + `.toolbar`；替代 `MainTopBar` / `DetailTopBar` / `ProgressiveBlurTopBar`。
- [ ] 日期行、筛选等改为 `.toolbar` 项或 `safeAreaInset(edge: .top)`。
- [ ] 主容器改为系统 `TabView`（iOS 18+ `Tab` API；iOS 26 `tabBarMinimizeBehavior(.onScrollDown)`、搜索 `Tab(role: .search)`）；取消横向滑动切 tab。
- [ ] iPad：`TabView` + `.tabViewStyle(.sidebarAdaptable)`（iOS 18+），iOS 17 回退 `NavigationSplitView`；以 `horizontalSizeClass` 替代 `metrics.isWide`。
- [ ] 删除 `.native` 路径中对 `PexiovLayout` 手算 inset 的依赖，交给安全区。
- [ ] 详情转场：iOS 18+ `.navigationTransition(.zoom(sourceID:in:))` + `.matchedTransitionSource`，iOS 17 保留现有实现。
- 验收：边缘返回、点状态栏回顶、键盘避让、横屏、分屏、iPad 侧栏均正常。

### P4 · 内容卡片（3–4 天）· 观感变化：大 · 受 `uiStyle` / 卡片风格开关控制
- [ ] 新增卡片风格设置：`简洁（iOS）` / `倒影（经典）`。
- [ ] `IllustTile` 简洁版：原比例图片（不裁切）+ 下方标题 / 作者 / 收藏数（语义字体，自适应高度），圆角使用 `ContainerRelativeShape` / 系统连续圆角。
- [ ] 倒影版：带高随字号自适应；倒影计算移出主线程并缓存（已有 `CardCache`，复核）。
- [ ] `Masonry` 列数按可用宽度自适应（例：最小列宽 160pt），边距用系统 layout margins；保留原比例瀑布流。
- [ ] `PixivisionCarousel` 改为横向 `ScrollView` + `.scrollTargetBehavior(.viewAligned)` + `.containerRelativeFrame`，露出下一张边缘。
- [ ] 卡片补 `accessibilityLabel`（标题 · 作者 · 收藏数）与 `accessibilityAction`（收藏）。
- 验收：iPhone / iPad 列数合理；滚动帧率不低于现状（Instruments 对比）；VoiceOver 可浏览与收藏。

### P5 · 收尾（1–2 天）
- [ ] 沉浸式页面（看图、小说阅读器、Ugoira）补 VoiceOver、`accessibilityReduceMotion`、`.statusBarHidden` 规范。
- [ ] 截图对照 `screenshots/after/`，更新 README 与 DIFFERENCES.md。
- [ ] 评估是否将 `.native` 设为默认，并决定 `classic` 的保留周期。

## 4. 保留自绘（不在替换范围）
`Masonry` 布局算法、`IllustReflection`（经典风格）、`UgoiraPlayerView`、`ImageViewerScreen` 手势、`NovelReaderScreen`、`AppIconView` / `SVGPath`。

## 5. 风险与对策

| 风险 | 对策 |
|---|---|
| 品牌辨识度下降 | 双风格开关；倒影卡片保留为可选 |
| 老用户失去「左右滑切 tab」 | 仅在 `.native` 下取消；更新日志说明 |
| iOS 17 与 26 观感差异 | 接受系统差异，不手工仿 Liquid Glass |
| edge-to-edge 滚动到状态栏下的效果 | 用 `toolbarBackground` / iOS 26 `scrollEdgeEffectStyle`，逐页验收 |
| 改动面大导致回归 | 每阶段独立 PR + `xcodebuild test` + 截图对照 |

## 6. 验收清单（每阶段）
- `xcodebuild -scheme Pexiov -destination 'generic/platform=iOS Simulator' build`
- `xcodebuild test`（iPhone 17 模拟器）
- `swift test --package-path Packages/PexiovCore`
- 截图：浅/深色 × 默认/AX5 字号 × iPhone/iPad
- Accessibility Inspector 审计无高优先级问题

## 7. 估时汇总
P0 0.5 · P1 1–2 · P2 2–3 · P3 3–5 · P4 3–4 · P5 1–2 ≈ **11–17 人天**
