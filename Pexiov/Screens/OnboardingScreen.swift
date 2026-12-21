import SwiftUI
import PexiovCore

/// 首次引导（对应原版 `OnboardingScreen.kt`）：
/// 使用说明 → 默认启动页 → 手势练习 → 外观设置 → 完成确认；只有最后一步才写回偏好。
@MainActor
struct OnboardingScreen: View {
    let onFinish: () -> Void
    let onExit: () -> Void

    private enum Step: Int, CaseIterable {
        case notice
        case home
        case gestures
        case setup
        case finish
    }

    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @State private var step: Step = .notice
    @State private var agreed = false
    @State private var startTab: HomeTab
    @State private var columns: Int
    @State private var haptic: Bool
    @State private var demoStarred = false
    @State private var demoEditorOpen = false

    private let columnOptions: [(Int, String)] = [(1, "单列大卡"), (2, "两列"), (3, "三列"), (4, "四列"), (5, "五列")]

    init(onFinish: @escaping () -> Void, onExit: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onExit = onExit
        let settings = SettingsStore.shared
        _startTab = State(initialValue: settings.startTab)
        _columns = State(initialValue: settings.gridColumns)
        _haptic = State(initialValue: settings.haptic)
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
                    Text(step == .finish ? "开始使用" : "下一步")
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
        step != .notice || agreed
    }

    private var topBar: some View {
        HStack {
            Button {
                Haptics.shared.impact(.light)
                if step == .notice {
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
            .accessibilityLabel(step == .notice ? "退出引导" : "上一步")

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
                Text("跳过")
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

    private var title: String {
        switch step {
        case .notice: return "开始前看一下"
        case .home: return "默认启动页"
        case .gestures: return "收藏手势"
        case .setup: return "外观设置"
        case .finish: return "Pexiov"
        }
    }

    private var hint: String? {
        switch step {
        case .notice: return nil
        case .home: return "下次启动时会打开这一页喵"
        case .gestures: return "轻点收藏，长按编辑；先在这里练一练喵"
        case .setup: return "挑一个顺眼的排列，之后也能在设置里改"
        case .finish: return "准备好了，开始探索吧喵"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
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
    private var noticeStep: some View {
        NexioCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                noticeParagraph(
                    title: nil,
                    text: "Pexiov 是第三方客户端，与 pixiv 官方无关；作品版权归原作者所有，请勿转载或商用。"
                )
                noticeParagraph(
                    title: "本地数据",
                    text: "登录令牌保存在系统钥匙串；星标、浏览历史、追更、下载与设置只留在本机，不会上传到任何第三方服务器。"
                )
                noticeParagraph(
                    title: "可选功能",
                    text: "AI 翻译、通知提醒等扩展功能由你自行选择开启；开启 AI 翻译时，对应内容会发送给你配置的翻译服务。"
                )
                Divider().background(colors.dividerLine)
                Button {
                    if let url = URL(string: "https://policies.pixiv.net/") { openURL(url) }
                } label: {
                    HStack {
                        Text("pixiv 使用条款")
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
                    if let url = URL(string: "https://policies.pixiv.net/zh/privacy_policy.html") { openURL(url) }
                } label: {
                    HStack {
                        Text("隐私政策")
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
                Text("我已了解并同意上述说明")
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
                    Text("爱心按钮 · 试试轻点和长按")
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
                         ? "长按打开了收藏编辑：这里能选公开 / 私密和标签喵"
                         : (demoStarred ? "已加本地星标，再点一下取消" : "轻点爱心加星标，长按打开收藏编辑"))
                        .font(.system(size: 12))
                        .foregroundStyle(demoEditorOpen ? colors.primary : colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }

            gestureRow(icon: "hand.draw.fill", title: "拖动底栏", detail: "按住底部胶囊左右拖动，松手会落回最近的页面")
            gestureRow(icon: "rectangle.on.rectangle.angled", title: "双指缩放", detail: "看图时双指放大到 6 倍，双击快速放大 / 复原")
            gestureRow(icon: "arrow.up.arrow.down", title: "竖读切换", detail: "多页漫画可在看图页顶部切换左右翻页 / 上下滚动")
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
                    Text("排列列数")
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
                        Text("触感反馈")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                        Text("拖动底栏、按卡片的时候轻轻震一下喵")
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
                summaryRow("默认启动页", startTab.label)
                summaryRow("排列列数", columnOptions.first(where: { $0.0 == columns })?.1 ?? "两列")
                summaryRow("触感反馈", haptic ? "开启" : "关闭")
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
        settings.markGuideState(.complete)
        Haptics.shared.success()
        onFinish()
    }
}
