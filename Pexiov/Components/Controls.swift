import SwiftUI
import UIKit
import PexiovCore

// MARK: - 卡片

/// NexioUI Card 的 iOS 对应：连续曲率圆角 + 实色底 + 轻微投影（不自绘玻璃）。
@MainActor
struct NexioCard<Content: View>: View {
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 12
    var fill: Color? = nil
    var showShadow: Bool = true
    @ViewBuilder let content: () -> Content

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill ?? colors.card)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(colors.outline.opacity(colorScheme == .dark ? 0.20 : 0.08), lineWidth: 0.8)
            )
            .shadow(
                color: Color.black.opacity(showShadow ? (colorScheme == .dark ? 0.26 : 0.055) : 0),
                radius: 10,
                x: 0,
                y: 4
            )
    }
}

/// 小标题（设置分组、相关推荐等）。
@MainActor
struct SmallTitle: View {
    let text: String
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(colors.onSurfaceVariant)
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 设置分组：小标题 + 卡片（行铺满卡面、首尾相贴）。
@MainActor
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SmallTitle(text: title)
            NexioCard(cornerRadius: 20, padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    content()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 空态 / 错误态卡片。
@MainActor
struct StateCard: View {
    let text: String
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        NexioCard(padding: 0) {
            HStack {
                Spacer()
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .frame(height: 120)
        }
    }
}

// MARK: - 按钮

/// 扁平文字按钮（NexioUI FlatTextButton 对应）：胶囊圆角底 + 居中文字。
@MainActor
struct FlatTextButton: View {
    let text: String
    var primary: Bool = false
    var enabled: Bool = true
    var fullWidth: Bool = false
    var destructive: Bool = false
    var icon: String? = nil
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                }
                Text(text)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(background)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var foreground: Color {
        if !enabled {
            if destructive { return colors.error.opacity(0.38) }
            return primary ? colors.onPrimary.opacity(0.5) : colors.onSurface.opacity(0.38)
        }
        if destructive { return colors.error }
        return primary ? colors.onPrimary : colors.onSurface
    }

    private var background: Color {
        if !enabled {
            if destructive { return colors.error.opacity(0.04) }
            return primary ? colors.primary.opacity(0.38) : colors.onSurface.opacity(0.04)
        }
        if destructive { return colors.error.opacity(0.1) }
        return primary ? colors.primary : colors.onSurface.opacity(0.065)
    }
}

// MARK: - 分段控件

/// NexioUI SegmentedControl 的 iOS 对应：玻璃胶囊容器 + 选中滑块。
@MainActor
struct NexioSegmentedControl: View {
    let options: [String]
    let selectedIndex: Int
    var selectOnPress: Bool = false
    var surfaceAlpha: Double = 1
    let onSelect: (Int) -> Void

    @ObservedObject private var material = AppMaterialSettings.shared
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                let selected = index == selectedIndex
                Button {
                    if selectOnPress || index != selectedIndex {
                        Haptics.shared.impact(.light)
                        onSelect(index)
                    }
                } label: {
                    Text(option)
                        .font(.system(size: 15, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? colors.onSurface : colors.onSurfaceVariant)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(selectedFill)
                                    .matchedGeometryEffect(id: "segmentedSelection", in: namespace)
                                    .shadow(color: Color.black.opacity(colorScheme == .light ? 0.06 : 0.2), radius: 4, x: 0, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background { containerBackground }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: selectedIndex)
    }

    private var selectedFill: Color {
        colorScheme == .dark ? colors.surfaceContainerHighest : Color.white
    }

    @ViewBuilder private var containerBackground: some View {
        if material.tier == .none || surfaceAlpha <= 0 {
            Capsule(style: .continuous).fill(colors.surfaceContainer)
        } else {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(Capsule(style: .continuous).fill(colors.surfaceContainer.opacity(material.tier == .liquid ? 0.35 : 0.55)))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity((colorScheme == .dark ? 0.14 : 0.55) * surfaceAlpha), lineWidth: 0.8)
                )
        }
    }
}

// MARK: - 设置行

enum RowPosition { case single, first, middle, last }

/// 行背景裁切：首尾行与卡片一致的 20pt 圆角，中间行直角。
extension View {
    @ViewBuilder
    func preferenceClip(_ position: RowPosition) -> some View {
        switch position {
        case .single:
            clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        case .first:
            clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 20, style: .continuous))
        case .last:
            clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 0, style: .continuous))
        case .middle:
            self
        }
    }
}

/// 带箭头设置行（ArrowPreference）。
@MainActor
struct ArrowRow: View {
    let title: String
    var summary: String? = nil
    var showChevron: Bool = true
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                    if let summary, !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 无箭头信息 / 可点击行（BasicComponent）。
@MainActor
struct BasicRow: View {
    let title: String
    var summary: String? = nil
    var onClick: (() -> Void)? = nil

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let content = HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 54)
        .contentShape(Rectangle())

        if let onClick {
            Button {
                Haptics.shared.impact(.light)
                onClick()
            } label: { content }
            .buttonStyle(.plain)
        } else {
            content
        }
    }
}

/// 开关设置行（SwitchPreference）。
@MainActor
struct SwitchRow: View {
    let title: String
    let summary: String
    let isOn: Binding<Bool>
    var enabled: Bool = true

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(colors.onSurface)
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(colors.primary)
                .disabled(!enabled)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 58)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// 下拉设置行（OptionDropdownMenu），用系统 Menu 承载选项。
@MainActor
struct MenuRow<MenuContent: View>: View {
    let title: String
    let summary: String
    var valueText: String? = nil
    var enabled: Bool = true
    @ViewBuilder let menuContent: () -> MenuContent

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Menu {
            menuContent()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                if let valueText, !valueText.isEmpty {
                    Text(valueText)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// NexioUI TextField 的 iOS 对应：小标签 + 圆角底输入框，可只读、可带尾部图标。
@MainActor
struct NexioTextField<Trailing: View>: View {
    let label: String
    @Binding var text: String
    var readOnly: Bool = false
    var keyboardType: UIKeyboardType = .default
    @ViewBuilder let trailing: () -> Trailing

    @Environment(\.pexiovColors) private var colors

    init(
        label: String,
        text: Binding<String>,
        readOnly: Bool = false,
        keyboardType: UIKeyboardType = .default,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.label = label
        self._text = text
        self.readOnly = readOnly
        self.keyboardType = keyboardType
        self.trailing = trailing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
            HStack(spacing: 8) {
                if readOnly {
                    Text(text.isEmpty ? " " : text)
                        .font(.system(size: 16))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                } else {
                    TextField("", text: $text)
                        .font(.system(size: 16))
                        .foregroundStyle(colors.onSurface)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(keyboardType)
                }
                trailing()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(colors.surfaceContainer)
        )
    }
}

extension NexioTextField where Trailing == EmptyView {
    init(label: String, text: Binding<String>, readOnly: Bool = false, keyboardType: UIKeyboardType = .default) {
        self.init(label: label, text: text, readOnly: readOnly, keyboardType: keyboardType) { EmptyView() }
    }
}

// MARK: - 弹窗 / Toast

/// OverlayDialog 的 iOS 对应：居中玻璃卡片 + 底部按钮行。
@MainActor
struct OverlayDialog<Buttons: View>: View {
    let title: String
    let summary: String
    @ViewBuilder let buttons: () -> Buttons

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(summary)
                    .font(.system(size: 13))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                buttons()
                    .padding(.top, 10)
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(colors.card)
                    .shadow(color: Color.black.opacity(0.2), radius: 30, x: 0, y: 12)
            )
            .padding(.horizontal, 36)
        }
    }
}

/// 轻量 Toast（Android Toast 的 iOS 对应）。
@MainActor
struct ToastBanner: View {
    let text: String
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                Capsule(style: .continuous)
                    .fill(colors.surfaceContainerHigh)
                    .shadow(color: Color.black.opacity(0.15), radius: 12, x: 0, y: 4)
            )
            .padding(.horizontal, 32)
    }
}

/// 顶部轻提示：给页面挂一个短暂显示的 toast。
@MainActor
final class ToastPresenter: ObservableObject {
    @Published var text: String?
    private var task: Task<Void, Never>?

    func show(_ message: String, duration: Double = 1.6) {
        text = message
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.text = nil
        }
    }
}

@MainActor
struct ToastOverlay: ViewModifier {
    @ObservedObject var presenter: ToastPresenter

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text = presenter.text {
                ToastBanner(text: text)
                    .padding(.bottom, 90)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: presenter.text)
    }
}
