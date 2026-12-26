import SwiftUI
import PexiovCore

/// 首次引导（对应原版 `OnboardingScreen.kt`）：
/// 选择语言 → 使用说明 → 默认启动页 → 手势练习 → 外观设置 → 完成确认；
/// 语言选中即生效并持久化，其余偏好只有最后一步才写回。
@MainActor
struct OnboardingScreen: View {
    let onFinish: () -> Void
    let onExit: () -> Void

    private enum Step: Int, CaseIterable {
        case language
        case notice
        case home
        case gestures
        case setup
        case finish
    }

    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @State private var step: Step = .language
    @State private var agreed = false
    @State private var startTab: HomeTab
    @State private var columns: Int
    @State private var haptic: Bool
    @State private var themeMode: ThemeMode
    @State private var demoStarred = false
    @State private var demoEditorOpen = false

    private var columnOptions: [(Int, String)] {
        [(1, I18n.t("单列大卡")), (2, I18n.t("两列")), (3, I18n.t("三列")), (4, I18n.t("四列")), (5, I18n.t("五列"))]
    }

    init(onFinish: @escaping () -> Void, onExit: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onExit = onExit
        let settings = SettingsStore.shared
        _startTab = State(initialValue: settings.startTab)
        _columns = State(initialValue: settings.gridColumns)
        _haptic = State(initialValue: settings.haptic)
        _themeMode = State(initialValue: settings.themeMode)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [colors.primary.opacity(0.16), colors.pageBackground],
                startPoint: .topLeading,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        iconHeader
                        Text(title)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .multilineTextAlignment(.center)
                        if let hint {
                            Text(hint)
                                .font(.system(size: 14))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        content
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }

                Button {
                    advance()
                } label: {
                    Text(step == .finish ? I18n.t("开始使用") : I18n.t("下一步"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.onPrimary)
                        .frame(maxWidth: 480)
                        .frame(height: 54)
                        .background(
                            Capsule(style: .continuous)
                                .fill(canAdvance ? colors.primary : colors.onSurface.opacity(0.12))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canAdvance)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
            }
        }
        .onChange(of: step) { _, _ in
            Haptics.shared.impact(.light)
        }
    }

    private var canAdvance: Bool {
        switch step {
        case .language: return true
        case .notice: return agreed
        default: return true
        }
    }

    private var languageSummary: String {
        let current = LanguageSettings.shared.language
        return current == .system ? I18n.t("跟随系统") : current.nativeLabel
    }

    private func languageLabel(_ language: AppLanguage) -> String {
        language == .system ? I18n.t("跟随系统") : language.nativeLabel
    }

    private var topBar: some View {
        HStack {
            Button {
                Haptics.shared.impact(.light)
                if step == .language {
                    onExit()
                } else if let previous = Step(rawValue: step.rawValue - 1) {
                    withAnimation(.easeInOut(duration: 0.2)) { step = previous }
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step == .language ? I18n.t("退出引导") : I18n.t("上一步"))

            Spacer()

            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.rawValue) { item in
                    Capsule(style: .continuous)
                        .fill(item == step ? colors.primary : colors.onSurface.opacity(0.16))
                        .frame(width: item == step ? 24 : 6, height: 6)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: step)

            Spacer()

            Button {
                onExit()
            } label: {
                Text(I18n.t("跳过"))
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(height: 44)
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var iconHeader: some View {
        let icon: String = {
            switch step {
            case .language: return "globe"
            case .notice: return "lock.shield.fill"
            case .home: return "house.fill"
            case .gestures: return "heart.fill"
            case .setup: return "slider.horizontal.3"
            case .finish: return "checkmark.seal.fill"
            }
        }()
        ZStack {
            Circle()
                .fill(colors.card.opacity(0.9))
            Image(systemName: icon)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(colors.primary)
        }
        .frame(width: 68, height: 68)
        .padding(.top, 8)
    }

    private var policyURL: String {
        switch LanguageSettings.shared.resolvedScript {
        case .ja: return "https://policies.pixiv.net/"
        case .en: return "https://policies.pixiv.net/en.html"
        default: return "https://policies.pixiv.net/"
        }
    }

    private var privacyURL: String {
        switch LanguageSettings.shared.resolvedScript {
        case .ja: return "https://policies.pixiv.net/ja/privacy_policy.html"
        case .en: return "https://policies.pixiv.net/en/privacy_policy.html"
        default: return "https://policies.pixiv.net/zh/privacy_policy.html"
        }
    }

    private var title: String {
        switch step {
        case .language: return I18n.t("选择语言")
        case .notice: return I18n.t("开始前看一下")
        case .home: return I18n.t("默认启动页")
        case .gestures: return I18n.t("收藏手势")
        case .setup: return I18n.t("外观设置")
        case .finish: return "Pexiov"
        }
    }

    private var hint: String? {
        switch step {
        case .language: return nil
        case .notice: return nil
        case .home: return I18n.t("下次启动时会打开这一页喵")
        case .gestures: return I18n.t("轻点收藏，长按编辑；先在这里练一练喵")
        case .setup: return I18n.t("挑一个顺眼的主题和排列，之后也能在设置里改")
        case .finish: return I18n.t("准备好了，开始探索吧喵")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .language:
            languageStep
        case .notice:
            noticeStep
        case .home:
            homeStep
        case .gestures:
            gesturesStep
        case .setup:
            setupStep
        case .finish:
            finishStep
        }
    }

    @ViewBuilder
    private var languageStep: some View {
        VStack(spacing: 8) {
            ForEach(AppLanguage.allCases, id: \.self) { language in
                let selected = language == LanguageSettings.shared.language
                Button {
                    Haptics.shared.impact(.light)
                    LanguageSettings.shared.setLanguage(language)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: language == .system ? "gearshape.fill" : "globe")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 26)
                        Text(languageLabel(language))
                            .font(.system(size: 16, weight: selected ? .semibold : .regular))
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 15, weight: .semibold))
                        }
                    }
                    .foregroundStyle(selected ? colors.onPrimary : colors.onSurface)
                    .padding(.horizontal, 18)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(selected ? colors.primary : colors.card)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var noticeStep: some View {
        NexioCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                noticeParagraph(
                    title: nil,
                    text: I18n.t("Pexiov 是第三方客户端，与 pixiv 官方无关；作品版权归原作者所有，请勿转载或商用。")
                )
                noticeParagraph(
                    title: I18n.t("本地数据"),
                    text: I18n.t("登录令牌保存在系统钥匙串；星标、浏览历史、追更、下载与设置只留在本机，不会上传到任何第三方服务器。")
                )
                noticeParagraph(
                    title: I18n.t("可选功能"),
                    text: I18n.t("AI 翻译、通知提醒等扩展功能由你自行选择开启；开启 AI 翻译时，对应内容会发送给你配置的翻译服务。")
                )
                Divider().background(colors.dividerLine)
                Button {
                    if let url = URL(string: policyURL) { openURL(url) }
                } label: {
                    HStack {
                        Text(I18n.t("pixiv 使用条款"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(colors.primary)
                        Spacer()
                        Image(systemName: "link")
                            .font(.system(size: 14))
                            .foregroundStyle(colors.primary)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button {
                    if let url = URL(string: privacyURL) { openURL(url) }
                } label: {
                    HStack {
                        Text(I18n.t("隐私政策"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(colors.primary)
                        Spacer()
                        Image(systemName: "link")
                            .font(.system(size: 14))
                            .foregroundStyle(colors.primary)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }

        Button {
            Haptics.shared.impact(.light)
            agreed.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: agreed ? "checkmark.square.fill" : "square")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(agreed ? colors.primary : colors.outline)
                Text(I18n.t("我已了解并同意上述说明"))
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func noticeParagraph(title: String?, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
            }
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurface.opacity(0.82))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var homeStep: some View {
        VStack(spacing: 8) {
            ForEach(HomeTab.allCases, id: \.self) { tab in
                let selected = tab == startTab
                Button {
                    Haptics.shared.impact(.light)
                    startTab = tab
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: iconName(for: tab))
                            .font(.system(size: 19, weight: .semibold))
                            .frame(width: 26)
                        Text(tab.label)
                            .font(.system(size: 16, weight: selected ? .semibold : .regular))
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 15, weight: .semibold))
                        }
                    }
                    .foregroundStyle(selected ? colors.onPrimary : colors.onSurface)
                    .padding(.horizontal, 18)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(selected ? colors.primary : colors.card)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var gesturesStep: some View {
        VStack(spacing: 10) {
            NexioCard(cornerRadius: 20, padding: 16) {
                VStack(spacing: 12) {
                    Text(I18n.t("爱心按钮 · 试试轻点和长按"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                    Button {
                        Haptics.shared.impact(.light)
                        demoStarred.toggle()
                        demoEditorOpen = false
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(colors.surfaceVariant)
                                .frame(height: 120)
                            Image(systemName: demoStarred ? "heart.fill" : "heart")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(demoStarred ? colors.primary : colors.onSurfaceVariant)
                                .frame(width: 54, height: 54)
                                .background(Circle().fill(colors.card))
                                .padding(12)
                        }
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                            Haptics.shared.impact(.medium)
                            demoEditorOpen = true
                        }
                    )
                    Text(demoEditorOpen
                         ? I18n.t("长按打开了收藏编辑：这里能选公开 / 私密和标签喵")
                         : (demoStarred ? I18n.t("已加本地星标，再点一下取消") : I18n.t("轻点爱心加星标，长按打开收藏编辑")))
                        .font(.system(size: 12))
                        .foregroundStyle(demoEditorOpen ? colors.primary : colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }

            gestureRow(icon: "hand.draw.fill", title: I18n.t("拖动底栏"), detail: I18n.t("按住底部胶囊左右拖动，松手会落回最近的页面"))
            gestureRow(icon: "rectangle.on.rectangle.angled", title: I18n.t("双指缩放"), detail: I18n.t("看图时双指放大到 6 倍，双击快速放大 / 复原"))
            gestureRow(icon: "arrow.up.arrow.down", title: I18n.t("竖读切换"), detail: I18n.t("多页漫画可在看图页顶部切换左右翻页 / 上下滚动"))
        }
    }

    private func gestureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(colors.primary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var setupStep: some View {
        VStack(spacing: 10) {
            NexioCard(cornerRadius: 20, padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(I18n.t("主题模式"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    ChipFlowLayout(spacing: 8) {
                        ForEach(ThemeMode.allCases) { mode in
                            let selected = themeMode == mode
                            Button {
                                Haptics.shared.impact(.light)
                                themeMode = mode
                            } label: {
                                Text(mode.label)
                                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? colors.onPrimary : colors.onSurface)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? colors.primary : colors.surfaceVariant)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            NexioCard(cornerRadius: 20, padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(I18n.t("排列列数"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    ChipFlowLayout(spacing: 8) {
                        ForEach(columnOptions, id: \.0) { option in
                            let selected = columns == option.0
                            Button {
                                Haptics.shared.impact(.light)
                                columns = option.0
                            } label: {
                                Text(option.1)
                                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? colors.onPrimary : colors.onSurface)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? colors.primary : colors.surfaceVariant)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            NexioCard(cornerRadius: 20, padding: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(I18n.t("触感反馈"))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                        Text(I18n.t("拖动底栏、按卡片的时候轻轻震一下喵"))
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    Spacer(minLength: 0)
                    Toggle("", isOn: $haptic)
                        .labelsHidden()
                        .tint(colors.primary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    private var finishStep: some View {
        NexioCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                summaryRow(I18n.t("语言"), languageSummary)
                summaryRow(I18n.t("主题模式"), themeMode.label)
                summaryRow(I18n.t("默认启动页"), startTab.label)
                summaryRow(I18n.t("排列列数"), columnOptions.first(where: { $0.0 == columns })?.1 ?? I18n.t("两列"))
                summaryRow(I18n.t("触感反馈"), haptic ? I18n.t("开启") : I18n.t("关闭"))
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(colors.onSurfaceVariant)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(colors.onSurface)
        }
    }

    private func iconName(for tab: HomeTab) -> String {
        switch tab {
        case .recommend: return "megaphone.fill"
        case .ranking: return "arrow.up.arrow.down"
        case .feed: return "person.2.fill"
        case .favorites: return "heart.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }

    private func advance() {
        if step != .finish {
            guard canAdvance, let next = Step(rawValue: step.rawValue + 1) else { return }
            withAnimation(.easeInOut(duration: 0.22)) {
                step = next
            }
            return
        }
        let settings = SettingsStore.shared
        if startTab != settings.startTab { settings.updateStartTab(startTab) }
        if columns != settings.gridColumns { settings.updateGridColumns(columns) }
        if haptic != settings.haptic { settings.updateHaptic(haptic) }
        if themeMode != settings.themeMode { settings.updateThemeMode(themeMode) }
        settings.markGuideState(.complete)
        Haptics.shared.success()
        onFinish()
    }
}
