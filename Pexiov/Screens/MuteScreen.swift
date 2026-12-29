import SwiftUI
import PexiovCore

/// 屏蔽管理（对应 Android 原版 `MuteScreen.kt`）：查看并解除本机屏蔽的作品 / 画师 / 标签 / 小说。
@MainActor
struct MuteScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var mutes = MuteStore.shared
    @State private var scrollOffset: CGFloat = 0
    @State private var tagInput = ""
    @State private var addError = ""

    private var grouped: [(MuteKind, String, [MuteEntry])] {
        let kinds: [(MuteKind, String)] = [
            (.work, L10n.muteMutedWorks),
            (.user, L10n.muteMutedArtists),
            (.tag, L10n.muteMutedTags),
            (.novel, L10n.muteMutedNovels),
        ]
        return kinds.compactMap { kind, title in
            let items = mutes.entries.filter { $0.kind == kind }
            return items.isEmpty ? nil : (kind, title, items)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    addTagCard
                    if grouped.isEmpty {
                        StateCard(text: L10n.muteNoMutedWorksArtistsOr)
                            .padding(.top, 24)
                    } else {
                        ForEach(Array(grouped.enumerated()), id: \.offset) { _, group in
                            VStack(alignment: .leading, spacing: 8) {
                                SmallTitle(text: group.1)
                                NexioCard(cornerRadius: 20, padding: 0) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.2.enumerated()), id: \.offset) { _, entry in
                                            HStack(spacing: 12) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(entry.label)
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundStyle(colors.onSurface)
                                                        .lineLimit(1)
                                                    Text(entry.value)
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(colors.onSurfaceVariant)
                                                        .lineLimit(1)
                                                }
                                                Spacer(minLength: 0)
                                                FlatTextButton(text: L10n.commonUnmute) {
                                                    Haptics.shared.impact(.light)
                                                    withAnimation(.easeOut(duration: 0.18)) {
                                                        mutes.setMuted(entry, false)
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.muteManageMutes,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private var addTagCard: some View {
        NexioCard(cornerRadius: 20, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.muteAddMutedTagManually)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                HStack(spacing: 8) {
                    TextField(L10n.muteEnterATagToMute, text: $tagInput)
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurface)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { addTag() }
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(colors.surfaceVariant)
                        )
                    FlatTextButton(text: L10n.bookmarkAdd, primary: true) {
                        addTag()
                    }
                    .disabled(tagInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !addError.isEmpty {
                    Text(addError)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.error)
                }
            }
        }
    }

    private func addTag() {
        let raw = tagInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let entry = MuteEntry.tag(name: raw) else {
            addError = L10n.muteTagCannotBeEmpty
            return
        }
        if mutes.contains(entry) {
            addError = L10n.muteThisTagIsAlreadyMuted
            return
        }
        Haptics.shared.impact(.light)
        mutes.setMuted(entry, true)
        tagInput = ""
        addError = ""
    }
}
