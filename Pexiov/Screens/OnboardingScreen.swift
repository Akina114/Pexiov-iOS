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
        [(1, L10n.onboardingSingleColumn), (2, L10n.onboardingN2Columns), (3, L10n.onboardingN3Columns), (4, L10n.onboardingN4Columns), (5, L10n.onboardingN5Columns)]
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
                    Text(step == .finish ? L10n.onboardingGetStarted : L10n.onboardingNext)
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
        return current == .system ? L10n.commonFollowSystem : current.nativeLabel
    }

    private func languageLabel(_ language: AppLanguage) -> String {
        language == .system ? L10n.commonFollowSystem : language.nativeLabel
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
            .accessibilityLabel(step == .language ? L10n.onboardingExitGuide : L10n.onboardingPrevious)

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
                Text(L10n.onboardingSkip)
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
        case .language: return L10n.onboardingChooseLanguage
        case .notice: return L10n.onboardingBeforeYouStart
        case .home: return L10n.onboardingStartPage
        case .gestures: return L10n.onboardingBookmarkGestures
        case .setup: return L10n.onboardingAppearance
        case .finish: return "Pexiov"
        }
    }

    private var hint: String? {
        switch step {
        case .language: return nil
        case .notice: return nil
        case .home: return L10n.onboardingThisPageWillOpenOn
        case .gestures: return L10n.onboardingTapToSaveHoldTo
        case .setup: return L10n.onboardingPickAThemeAndLayout
        case .finish: return L10n.onboardingYouReAllSetLet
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
                    text: L10n.onboardingPexiovIsAThirdParty
                )
                noticeParagraph(
                    title: L10n.onboardingLocalData,
                    text: L10n.onboardingYourSignInTokenIs
                )
                noticeParagraph(
                    title: L10n.onboardingOptionalFeatures,
                    text: L10n.onboardingOptionalFeaturesLikeAiTranslation
                )
                Divider().background(colors.dividerLine)
                Button {
                    if let url = URL(string: policyURL) { openURL(url) }
                } label: {
                    HStack {
                        Text(L10n.onboardingPixivTermsOfUse)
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
                        Text(L10n.onboardingPrivacyPolicy)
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
                Text(L10n.onboardingIUnderstandAndAgreeTo)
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
                    Text(L10n.onboardingHeartButtonTryTappingAnd)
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
                         ? L10n.onboardingHoldingOpenedBookmarkEditingWhere
                         : (demoStarred ? L10n.onboardingAddedToLocalFavoritesTap : L10n.onboardingTapTheHeartToSave))
                        .font(.system(size: 12))
                        .foregroundStyle(demoEditorOpen ? colors.primary : colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }

            gestureRow(icon: "hand.draw.fill", title: L10n.onboardingDragTheTabBar, detail: L10n.onboardingHoldTheBottomPillAnd)
            gestureRow(icon: "rectangle.on.rectangle.angled", title: L10n.onboardingPinchToZoom, detail: L10n.onboardingInTheViewerPinchTo)
            gestureRow(icon: "arrow.up.arrow.down", title: L10n.onboardingVerticalReading, detail: L10n.onboardingForMultiPageMangaSwitch)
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
                    Text(L10n.onboardingThemeMode)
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
                    Text(L10n.onboardingGridColumns)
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
                        Text(L10n.onboardingHaptics)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                        Text(L10n.onboardingLightHapticFeedbackWhenDragging)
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
                summaryRow(L10n.onboardingLanguage, languageSummary)
                summaryRow(L10n.onboardingThemeMode, themeMode.label)
                summaryRow(L10n.onboardingStartPage, startTab.label)
                summaryRow(L10n.onboardingGridColumns, columnOptions.first(where: { $0.0 == columns })?.1 ?? L10n.onboardingN2Columns)
                summaryRow(L10n.onboardingHaptics, haptic ? L10n.onboardingOn : L10n.commonClose)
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
