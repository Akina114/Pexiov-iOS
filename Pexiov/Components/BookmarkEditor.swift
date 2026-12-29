import SwiftUI
import PexiovCore

/// 收藏编辑与全局收藏提示的根层宿主（对应原版 `BookmarkEditorHost`）。
/// 挂在 RootView 上，任意页面的爱心长按都能弹出编辑，并且同步提示全局可见。
@MainActor
struct BookmarkEditorHost: View {
    @ObservedObject private var favorites = FavoritesStore.shared

    var body: some View {
        ZStack {
            if let edit = favorites.editor,
               edit.owner == favorites.currentOwner,
               favorites.currentOwner > 0 {
                BookmarkEditorView(edit: edit)
                    .id(edit.id)
                    .transition(.opacity)
                    .zIndex(2)
            }
            if let notice = favorites.noticeText ?? favorites.persistenceError {
                ToastBanner(text: notice)
                    .padding(.bottom, 110)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
                    .zIndex(3)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: favorites.editor?.id)
        .animation(.easeInOut(duration: 0.2), value: favorites.noticeText)
        .animation(.easeInOut(duration: 0.2), value: favorites.persistenceError)
    }
}

/// 收藏编辑器（对应原版 `BookmarkEditor.kt`）：先读取服务端状态，再提交公开/私密与标签。
@MainActor
private struct BookmarkEditorView: View {
    let edit: FavoritesStore.BookmarkEdit

    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    @State private var attempt = 0
    @State private var detail: BookmarkDetail?
    @State private var failure: String?
    @State private var saving = false
    @State private var deleting = false
    @State private var choosingTag = false
    @State private var initialized = false
    @State private var mode: BookmarkVisibility = .private
    @State private var selected: Set<String> = []
    @State private var draft = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(edit.work.title.isEmpty ? "PID \(edit.work.id)" : edit.work.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    BookmarkNote(text: "\(auth.userName) · UID \(edit.owner)")

                    if !saving, (detail != nil || failure != nil), favorites.needsRetry(edit.work.id) {
                        FlatTextButton(text: L10n.bookmarkRetrySync, fullWidth: true) {
                            dismiss(retry: true)
                        }
                    }

                    if let failure {
                        BookmarkNote(text: failure, error: true)
                        FlatTextButton(text: L10n.bookmarkReload, fullWidth: true) {
                            attempt += 1
                        }
                    } else if let detail {
                        form(detail)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    }

                    FlatTextButton(text: L10n.commonCancel, enabled: !saving, fullWidth: true) {
                        dismiss()
                    }
                }
                .padding(20)
                .frame(maxWidth: 340, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(colors.card)
                        .shadow(color: Color.black.opacity(0.2), radius: 30, x: 0, y: 12)
                )
                .padding(.horizontal, 24)
                .padding(.vertical, 60)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if choosingTag {
                BookmarkTagPickerView(
                    owner: edit.owner,
                    visibility: mode,
                    filtering: false,
                    onPick: { tag in
                        if let tag { selected.insert(tag) }
                        choosingTag = false
                    },
                    onDismiss: { choosingTag = false }
                )
                .zIndex(4)
            }
        }
        .task(id: attempt) {
            failure = nil
            detail = nil
            do {
                let loaded = try await favorites.inspect(edit)
                guard favorites.editor?.id == edit.id else { return }
                detail = loaded
                if !initialized {
                    mode = loaded.saved?.visibility ?? .private
                    selected = loaded.saved?.tags ?? []
                    initialized = true
                }
            } catch is CancellationError {
            } catch {
                guard favorites.editor?.id == edit.id else { return }
                failure = L10n.bookmarkCouldnTReadBookmarkDetails
            }
        }
    }

    @ViewBuilder
    private func form(_ detail: BookmarkDetail) -> some View {
        if saving {
            BookmarkNote(text: L10n.bookmarkCheckingYourBookmarkAndTags)
        } else if deleting {
            BookmarkNote(text: L10n.bookmarkDeleteThisBookmarkAndIts, error: true)
            FlatTextButton(text: L10n.bookmarkDelete, fullWidth: true, destructive: true) {
                submit(nil)
            }
            FlatTextButton(text: L10n.commonBack, fullWidth: true) {
                deleting = false
            }
        } else {
            let modes = BookmarkVisibility.allCases
            NexioSegmentedControl(
                options: modes.map(\.label),
                selectedIndex: modes.firstIndex(of: mode) ?? 1
            ) { index in
                mode = modes[index]
            }

            if mode == .public {
                BookmarkNote(text: L10n.bookmarkOthersCanSeeThisBookmark)
            }

            let typed = bookmarkTags(draft)
            let target = BookmarkSelection(visibility: mode, tags: selected.union(typed))
            let suggestions: [String] = {
                var seen = Set<String>()
                var result: [String] = []
                for tag in selected.sorted() + detail.suggestions + edit.work.tags {
                    guard BookmarkSelection.isValidTag(tag), seen.insert(tag).inserted else { continue }
                    result.append(tag)
                }
                return result
            }()

            NexioTextField(label: L10n.bookmarkSeparateBookmarkTagsWithSpaces, text: $draft)

            if !target.valid {
                BookmarkNote(text: L10n.bookmarkRemoveTagsContainingSpacesOr, error: true)
            }

            HStack(spacing: 8) {
                FlatTextButton(text: L10n.bookmarkAdd, enabled: !typed.isEmpty && target.valid) {
                    selected = target.tags
                    draft = ""
                }
                FlatTextButton(text: L10n.bookmarkExistingTags) {
                    choosingTag = true
                }
            }

            ChipFlowLayout(spacing: 6) {
                ForEach(suggestions, id: \.self) { tag in
                    let active = selected.contains(tag)
                    Button {
                        Haptics.shared.impact(.light)
                        if active {
                            selected.remove(tag)
                        } else {
                            selected.insert(tag)
                        }
                    } label: {
                        Text(active ? "\(tag)  ×" : "+ \(tag)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(active ? colors.onPrimaryContainer : colors.onSurfaceVariant)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(active ? colors.primaryContainer : colors.secondaryContainer)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            FlatTextButton(
                text: mode == .public ? L10n.bookmarkSaveAsPublicBookmark : L10n.bookmarkSaveAsPrivateBookmark,
                enabled: target.valid && target != detail.saved,
                fullWidth: true
            ) {
                submit(target)
            }

            if detail.saved != nil {
                FlatTextButton(text: L10n.bookmarkDeleteFromPixiv, fullWidth: true, destructive: true) {
                    deleting = true
                }
            }
        }
    }

    private func submit(_ target: BookmarkSelection?) {
        guard !saving else { return }
        let original = detail?.saved
        saving = true
        Task { @MainActor in
            do {
                try await favorites.submit(edit, original: original, target: target)
                if favorites.editor?.id == edit.id {
                    favorites.dismiss(edit)
                }
            } catch is CancellationError {
                if favorites.editor?.id == edit.id { saving = false }
            } catch {
                guard favorites.editor?.id == edit.id else { return }
                detail = nil
                failure = L10n.bookmarkCouldnTConfirmTheChange
                saving = false
            }
        }
    }

    private func dismiss(retry: Bool = false) {
        guard !saving else { return }
        favorites.dismiss(edit)
        if retry {
            favorites.retry(owner: edit.owner, id: edit.work.id)
        }
    }
}

@MainActor
private struct BookmarkNote: View {
    let text: String
    var error: Bool = false
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(error ? colors.error : colors.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 收藏标签选择器（对应原版 `BookmarkTagPicker`）：编辑时选已有标签，收藏页筛选时选所有/未分类。
@MainActor
struct BookmarkTagPickerView: View {
    let owner: Int64
    let visibility: BookmarkVisibility
    let filtering: Bool
    let onPick: (String?) -> Void
    let onDismiss: () -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var tags: [BookmarkTag] = []
    @State private var cursor: BookmarkCursor?
    @State private var loading = false
    @State private var failed = false
    @State private var finished = false
    @State private var generation = 0
    @State private var pageCount = 0

    static let untagged = "未分類"

    private var query: BookmarkQuery {
        BookmarkQuery(owner: owner, visibility: visibility, listTags: true)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.bookmarkBookmarkTags(String(describing: visibility.label)))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        if filtering {
                            tagRow(L10n.bookmarkAllTags, count: nil) { onPick(nil) }
                            tagRow(L10n.bookmarkUntagged, count: nil) { onPick(Self.untagged) }
                        }
                        ForEach(tags.filter { $0.name != Self.untagged }) { tag in
                            tagRow(tag.name, count: tag.count) {
                                onPick(tag.name)
                            }
                        }
                        footer
                    }
                }
                .frame(maxHeight: 380)
                FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                    onDismiss()
                }
            }
            .padding(20)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(colors.card)
                    .shadow(color: Color.black.opacity(0.2), radius: 30, x: 0, y: 12)
            )
            .padding(.horizontal, 24)
        }
        .task {
            await loadMore()
        }
    }

    @ViewBuilder
    private var footer: some View {
        if failed {
            VStack(spacing: 8) {
                BookmarkNote(text: L10n.commonCouldnTLoadPleaseTry)
                FlatTextButton(text: L10n.commonRetry) {
                    Task { await loadMore() }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(12)
        } else if !finished {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(12)
                .task(id: pageCount) {
                    await loadMore()
                }
        } else if tags.isEmpty {
            BookmarkNote(text: L10n.bookmarkNoTagsYetYouCan)
                .frame(maxWidth: .infinity)
                .padding(12)
        }
    }

    private func tagRow(_ name: String, count: Int?, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            HStack(spacing: 8) {
                Text(name)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let count {
                    Text("\(count)")
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loadMore() async {
        guard !loading, !finished else { return }
        let token = generation
        loading = true
        failed = false
        do {
            let page = try await BookmarkService.shared.tags(account: owner, query: query, cursor: cursor)
            guard token == generation else { return }
            var seen = Set(tags.map(\.name))
            var merged = tags
            for item in page.items where seen.insert(item.name).inserted {
                merged.append(item)
            }
            tags = merged
            cursor = page.next
            finished = page.next == nil
            pageCount += 1
        } catch is CancellationError {
        } catch {
            guard token == generation else { return }
            failed = true
        }
        if token == generation {
            loading = false
        }
    }
}

/// 卡片左上角的收藏按钮：点一下就地加星/取消，长按打开收藏编辑或重试同步。
@MainActor
struct FavoriteBadge: View {
    let illust: Illust
    var size: CGFloat = 30
    var iconSize: CGFloat = 14

    @ObservedObject private var favorites = FavoritesStore.shared

    var body: some View {
        let starred = favorites.contains(illust.id)
        let retry = favorites.needsRetry(illust.id)
        let syncing = favorites.syncing(illust.id)
        ZStack {
            Circle()
                .fill(Color.black.opacity(starred ? 0.55 : 0.34))
            Image(systemName: starred ? "heart.fill" : "heart")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(starred ? Color.white : Color.white.opacity(0.9))
            if retry || syncing {
                Circle()
                    .fill(retry ? Color(hex: 0xFFB64A) : Color.white)
                    .frame(width: max(6, size * 0.24), height: max(6, size * 0.24))
                    .offset(x: size * 0.34, y: -size * 0.34)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture {
            Haptics.shared.impact(.light)
            favorites.toggle(illust)
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            Haptics.shared.impact(.medium)
            favorites.edit(illust)
        }
        .accessibilityLabel(
            retry ? L10n.bookmarkSyncUnconfirmedHoldTheHeart : (syncing ? L10n.bookmarkSyncing : (starred ? L10n.commonRemoveFromLocalFavorites : L10n.commonAddToLocalFavorites))
        )
    }
}

/// 标签芯片流式布局（对应 Compose `FlowRow`；`maxRows` 有值时超出部分不显示）。
struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 6
    var maxWidth: CGFloat? = nil
    var maxRows: Int? = nil

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limitWidth = proposal.width ?? maxWidth ?? .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0
        var row = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > limitWidth {
                row += 1
                if let maxRows, row >= maxRows { break }
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxRowWidth = max(maxRowWidth, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxWidth ?? maxRowWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        var row = 0
        var overflow = false
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                row += 1
                if let maxRows, row >= maxRows { overflow = true }
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            if overflow {
                subview.place(
                    at: CGPoint(x: bounds.maxX + 10_000, y: bounds.maxY + 10_000),
                    proposal: ProposedViewSize(width: 0, height: 0)
                )
                continue
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
