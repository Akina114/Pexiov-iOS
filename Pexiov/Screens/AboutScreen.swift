import SwiftUI
import PexiovCore

/// 关于页（对应原版 `AboutScreen.kt`）：渐变流光底 + 应用图标 + 名称版本 + 信息卡 + 可展开致谢。
@MainActor
struct AboutScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @State private var thanksOpen = true
    @State private var checkingUpdate = false
    @State private var updateMessage = ""
    @State private var updateURL: URL?
    @State private var showUpdateAlert = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            BgEffectBackground(isDark: colorScheme == .dark)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 72)

                    AppIconView(size: 112)
                        .frame(maxWidth: .infinity)

                    Spacer().frame(height: 24)
                    Text("Pexiov")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7A3E8F))
                    Spacer().frame(height: 8)
                    Text("v\(AppInfo.version) (\(AppInfo.build))")
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurfaceVariant)

                    Spacer().frame(height: 56)

                    NexioCard(cornerRadius: 20, padding: 0) {
                        VStack(spacing: 0) {
                            ArrowRow(
                                title: L10n.commonCheckForUpdates,
                                summary: checkingUpdate ? L10n.commonChecking : L10n.aboutCurrentV(String(describing: AppInfo.version))
                            ) {
                                checkForUpdate()
                            }
                            ArrowRow(title: L10n.aboutOriginalRepoAndroid) {
                                open("https://github.com/Rinrroy/Pexiov")
                            }
                            ArrowRow(title: L10n.aboutIosPortRepository) {
                                open("https://github.com/Akina114/Pexiov-iOS")
                            }
                            ArrowRow(title: L10n.aboutLicense, summary: "AGPL-3.0") {
                                open("https://www.gnu.org/licenses/agpl-3.0.html")
                            }
                            ArrowRow(title: L10n.aboutDataSource, summary: "pixiv.net") {
                                open("https://www.pixiv.net")
                            }
                        }
                    }

                    Spacer().frame(height: 12)

                    NexioCard(cornerRadius: 20, padding: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                Haptics.shared.impact(.light)
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    thanksOpen.toggle()
                                }
                            } label: {
                                HStack {
                                    Text(L10n.aboutSpecialThanks)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(colors.onSurface)
                                    Spacer()
                                    Image(systemName: thanksOpen ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if thanksOpen {
                                VStack(spacing: 0) {
                                    ThanksRow(name: L10n.aboutIconDesign, author: "Alittlejelly") {
                                        open("https://github.com/Alittlejelly")
                                    }
                                    ThanksRow(name: L10n.aboutUiTweaksLandscapeSupport, author: "Sennagi") {
                                        open("https://github.com/Sennagi")
                                    }
                                    ThanksRow(name: "NexioUI", author: "HaoZai000") {
                                        open("https://github.com/HaoZai000/NexioUI")
                                    }
                                    ThanksRow(name: "SoftGlass", author: "HaoZai000") {
                                        open("https://github.com/HaoZai000/SoftGlass")
                                    }
                                    ThanksRow(name: "Miuix", author: "Yukonga") {
                                        open("https://github.com/compose-miuix-ui/miuix")
                                    }
                                    ThanksRow(name: "OkHttp", author: "Square") {
                                        open("https://github.com/square/okhttp")
                                    }
                                    ThanksRow(name: "Coil", author: "Coil-kt") {
                                        open("https://github.com/coil-kt/coil")
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 8)
                            }
                        }
                    }

                    Spacer().frame(height: 32)
                }
                .padding(.horizontal, 16)
            }

            // 返回：无玻璃圆底，直接用扁平图标按钮
            Button {
                router.pop()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 12)
            .padding(.top, 4)
            .accessibilityLabel(L10n.commonBack)
        }
        .alert(L10n.commonCheckForUpdates, isPresented: $showUpdateAlert) {
            if let updateURL {
                Button(L10n.aboutOpenDownloadPage) { openURL(updateURL) }
                Button(L10n.commonClose, role: .cancel) {}
            } else {
                Button(L10n.aboutOk, role: .cancel) {}
            }
        } message: {
            Text(updateMessage)
        }
    }

    private func checkForUpdate() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        Task {
            defer { checkingUpdate = false }
            do {
                if let release = try await UpdateChecker.latest() {
                    let notes = release.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    updateMessage = notes.isEmpty
                        ? L10n.aboutNewVersionAvailableCurrentV(String(describing: release.tag), String(describing: AppInfo.version))
                        : L10n.aboutNewVersionAvailableCurrentV2(String(describing: release.tag), String(describing: AppInfo.version), String(describing: notes.prefix(240)))
                    updateURL = URL(string: release.url)
                } else {
                    updateMessage = L10n.aboutYouReOnTheLatest(String(describing: AppInfo.version))
                    updateURL = nil
                }
            } catch {
                updateMessage = L10n.aboutUpdateCheckFailed(String(describing: ErrorText.of(error)))
                updateURL = nil
            }
            showUpdateAlert = true
        }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) {
            openURL(url)
        }
    }
}

@MainActor
private struct ThanksRow: View {
    let name: String
    let author: String
    let onClick: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            onClick()
        } label: {
            HStack(spacing: 8) {
                Text(name)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.primary)
                Spacer(minLength: 0)
                Text(author)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 动态流光背景（NexioUI BgEffectBackground 的 iOS 近似）：柔和色团缓慢漂移。
@MainActor
struct BgEffectBackground: View {
    let isDark: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let a = CGFloat(sin(time * 0.23) * 0.5 + 0.5)
            let b = CGFloat(cos(time * 0.17) * 0.5 + 0.5)
            let base = isDark ? Color(hex: 0x15121E) : Color(hex: 0xF3EEFB)
            let c1 = isDark ? Color(hex: 0x5B3E8C).opacity(0.42) : Color(hex: 0xD7C4FF).opacity(0.62)
            let c2 = isDark ? Color(hex: 0x8C3E6B).opacity(0.36) : Color(hex: 0xFFD3E8).opacity(0.68)
            let c3 = isDark ? Color(hex: 0x2F458C).opacity(0.40) : Color(hex: 0xC7D9FF).opacity(0.58)
            ZStack {
                base
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    Circle()
                        .fill(c1)
                        .frame(width: w * 1.15, height: w * 1.15)
                        .blur(radius: 90)
                        .position(x: w * (0.15 + 0.35 * a), y: h * (0.10 + 0.28 * b))
                    Circle()
                        .fill(c2)
                        .frame(width: w * 1.05, height: w * 1.05)
                        .blur(radius: 95)
                        .position(x: w * (0.85 - 0.35 * b), y: h * (0.22 + 0.18 * a))
                    Circle()
                        .fill(c3)
                        .frame(width: w * 1.2, height: w * 1.2)
                        .blur(radius: 110)
                        .position(x: w * (0.25 + 0.5 * b), y: h * (0.72 + 0.16 * a))
                }
            }
        }
    }
}
