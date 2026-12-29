import SwiftUI
import PexiovCore

/// 多选编辑期间由 App 主框架隐藏主顶栏/底栏，给顶部选择栏和底部批量操作栏让位。
@MainActor
final class MultiSelectChrome: ObservableObject {
    static let shared = MultiSelectChrome()

    @Published private(set) var editing = false
    private var activeTokens: Set<UUID> = []

    func setEditing(_ editing: Bool, token: UUID) {
        let changed: Bool
        if editing {
            changed = activeTokens.insert(token).inserted
        } else {
            changed = activeTokens.remove(token) != nil
        }
        guard changed else { return }
        self.editing = !activeTokens.isEmpty
    }
}

/// 长按多选编辑状态：各列表页面各持一份，卡片长按进入、点按切换、顶部全选、底部收藏/下载。
@MainActor
final class MultiSelectState: ObservableObject {
    @Published private(set) var editing = false
    @Published private(set) var selectedIds: Set<Int64> = []

    private var cache: [Int64: Illust] = [:]

    func begin(_ illust: Illust) {
        guard illust.id > 0 else { return }
        editing = true
        selectedIds = [illust.id]
        cache[illust.id] = illust
    }

    func toggle(_ illust: Illust) {
        guard illust.id > 0 else { return }
        cache[illust.id] = illust
        if selectedIds.contains(illust.id) {
            selectedIds.remove(illust.id)
        } else {
            selectedIds.insert(illust.id)
        }
    }

    func selectAll(_ items: [Illust]) {
        guard !items.isEmpty else { return }
        for item in items { cache[item.id] = item }
        let all = Set(items.map(\.id))
        if selectedIds == all {
            selectedIds = []
        } else {
            selectedIds = all
        }
    }

    func cancel() {
        editing = false
        selectedIds = []
        cache = [:]
    }

    /// 批量操作完成后保留编辑栏以展示结果，但清空已选项避免重复提交。
    func finishBatch() {
        selectedIds = []
        cache = [:]
    }

    /// 列表变化时剔除已不在当前列表中的选中 ID。
    func prune(availableIds: Set<Int64>) {
        let next = selectedIds.intersection(availableIds)
        guard next != selectedIds else { return }
        selectedIds = next
        cache = cache.filter { next.contains($0.key) }
    }

    /// 只读读取当前选择；不在渲染路径写 cache。
    func selectedIllusts(from items: [Illust]) -> [Illust] {
        var seen = Set<Int64>()
        var out: [Illust] = []
        for item in items where selectedIds.contains(item.id) && seen.insert(item.id).inserted {
            out.append(item)
        }
        for id in selectedIds where seen.insert(id).inserted {
            if let cached = cache[id] { out.append(cached) }
        }
        return out
    }
}

struct MultiSelectOutcome: Sendable {
    let success: Int
    let skipped: Int
    let failed: Int

    @MainActor
    var summaryText: String {
        L10n.commonBatchDoneSucceededSkippedFailed(String(describing: success),
            String(describing: skipped),
            String(describing: failed)
        )
    }
}

@MainActor
enum MultiSelectActions {
    static func favorite(_ items: [Illust]) async -> MultiSelectOutcome {
        await FavoritesStore.shared.batchFavorite(items)
    }

    static func unfavorite(_ items: [Illust]) async -> MultiSelectOutcome {
        await FavoritesStore.shared.batchUnfavorite(items)
    }

    static func download(_ items: [Illust]) async -> MultiSelectOutcome {
        let queue = DownloadQueue.shared
        var success = 0
        var skipped = 0
        for item in items {
            guard item.id > 0 else {
                skipped += 1
                continue
            }
            let count = max(item.pageCount, 1)
            let added = queue.enqueue(illust: item, indices: Array(0..<count))
            if added > 0 { success += 1 } else { skipped += 1 }
        }
        return MultiSelectOutcome(success: success, skipped: skipped, failed: 0)
    }
}

/// 多选编辑态底部悬浮操作栏：取消 / 已选 N 项 / 全选 / 收藏 / 下载。
@MainActor
struct MultiSelectOverlay: View {
    @ObservedObject var state: MultiSelectState
    let allItems: [Illust]
    let favoriteTitle: String
    let onFavorite: ([Illust]) async -> MultiSelectOutcome
    let onDownload: ([Illust]) async -> MultiSelectOutcome
    /// 二级页外层没有忽略安全区时，由调用方设置相对安全区内边缘的底部留白。
    var bottomInset: CGFloat? = nil

    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @State private var processing = false
    @State private var outcomeText: String?
    @State private var chromeToken = UUID()

    private var allSelected: Bool {
        guard !allItems.isEmpty else { return false }
        return state.selectedIds == Set(allItems.map(\.id))
    }

    var body: some View {
        Group {
            if state.editing {
                VStack {
                    Spacer(minLength: 0)
                    bottomBar
                }
                .padding(.bottom, resolvedBottomInset)
                .transition(.opacity)
            }
        }
        .onAppear {
            MultiSelectChrome.shared.setEditing(state.editing, token: chromeToken)
        }
        .onChange(of: state.editing) { _, editing in
            MultiSelectChrome.shared.setEditing(editing, token: chromeToken)
        }
        .onChange(of: allItems.map(\.id)) { _, ids in
            state.prune(availableIds: Set(ids))
        }
        .onDisappear {
            MultiSelectChrome.shared.setEditing(false, token: chromeToken)
        }
    }

    private var resolvedBottomInset: CGFloat {
        bottomInset ?? (metrics.isWide ? 20 : metrics.safeBottom + 20)
    }

    private var bottomBar: some View {
        let disabled = state.selectedIds.isEmpty || processing
        return VStack(spacing: 8) {
            if let outcomeText {
                Text(outcomeText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .liquidGlass(Capsule(style: .continuous))
            }

            HStack(spacing: 8) {
                floatingTextButton(
                    title: L10n.commonCancel,
                    tint: colors.onSurface,
                    enabled: true
                ) {
                    state.cancel()
                }

                Spacer(minLength: 0)
                Text(L10n.commonSelected(String(describing: state.selectedIds.count)))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Spacer(minLength: 0)

                floatingTextButton(
                    title: allSelected ? L10n.commonDeselectAll : L10n.commonSelectAll,
                    tint: colors.primary,
                    enabled: !allItems.isEmpty && !processing
                ) {
                    state.selectAll(allItems)
                }
            }

            HStack(spacing: 10) {
                floatingActionButton(
                    title: processing
                        ? L10n.commonWorking
                        : L10n.commonLabel(favoriteTitle, String(describing: state.selectedIds.count)),
                    icon: "heart.fill",
                    tint: colors.primary,
                    enabled: !disabled
                ) {
                    execute(onFavorite)
                }
                floatingActionButton(
                    title: processing
                        ? L10n.commonWorking
                        : L10n.commonDownload(String(describing: state.selectedIds.count)),
                    icon: "arrow.down.circle.fill",
                    tint: colors.onSurface,
                    enabled: !disabled
                ) {
                    execute(onDownload)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .liquidGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)
        .padding(.horizontal, 20)
    }

    private func floatingTextButton(
        title: String,
        tint: Color,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .contentShape(Capsule(style: .continuous))
                .liquidGlass(Capsule(style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    private func floatingActionButton(
        title: String,
        icon: String,
        tint: Color,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.shared.impact(.medium)
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .contentShape(Capsule(style: .continuous))
            .liquidGlass(Capsule(style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    private func execute(_ action: @escaping ([Illust]) async -> MultiSelectOutcome) {
        guard !processing else { return }
        let selected = state.selectedIllusts(from: allItems)
        guard !selected.isEmpty else { return }
        Haptics.shared.impact(.medium)
        processing = true
        outcomeText = nil
        Task { @MainActor in
            let outcome = await action(selected)
            processing = false
            outcomeText = outcome.summaryText
            state.finishBatch()
            if outcome.failed == 0 && outcome.success > 0 {
                Haptics.shared.success()
            } else {
                Haptics.shared.impact(.light)
            }
        }
    }
}
