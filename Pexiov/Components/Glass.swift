import SwiftUI
import PexiovCore

/// 四档材质（柔光 / 液态 / 清透磨砂 / 无材质）的玻璃背景。
/// 液态档在 iOS 26+ 走原生 Liquid Glass API，其余情况用 SwiftUI 材质 + 高光描边 + 折射感渐变自绘。
@MainActor
struct GlassBackground<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color? = nil

    @ObservedObject private var material = AppMaterialSettings.shared
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background { background }
    }

    @ViewBuilder private var background: some View {
        switch material.tier {
        case .none:
            shape.fill(colors.surfaceContainer)

        case .frosted:
            shape.fill(.regularMaterial)
                .overlay(shape.fill(colors.surface.opacity(colorScheme == .dark ? 0.25 : 0.40)))
                .overlay(specular)

        case .soft:
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(tint ?? Color.white.opacity(colorScheme == .dark ? 0.05 : 0.16)))
                .overlay(specular)

        case .liquid:
            if #available(iOS 26.0, *) {
                shape.fill(Color.clear)
                    .glassEffect(.regular, in: shape)
            } else {
                shape.fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.10 : 0.28),
                                    Color.clear,
                                    Color.white.opacity(colorScheme == .dark ? 0.05 : 0.10),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(specular)
            }
        }
    }

    private var specular: some View {
        shape.stroke(
            LinearGradient(
                colors: [
                    Color.white.opacity(colorScheme == .dark ? 0.32 : 0.80),
                    Color.white.opacity(0.05),
                    Color.white.opacity(colorScheme == .dark ? 0.18 : 0.38),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 0.9
        )
    }
}

@MainActor
extension View {
    func pexiovGlass<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        modifier(GlassBackground(shape: shape, tint: tint))
    }

    func glassCapsule(tint: Color? = nil) -> some View {
        pexiovGlass(Capsule(), tint: tint)
    }

    func glassRounded(_ radius: CGFloat, tint: Color? = nil) -> some View {
        pexiovGlass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint)
    }
}

/// 液态玻璃底：iOS 26+ 与底栏 Dock 同款原生 Liquid Glass（`.glassEffect`），
/// 旧系统回退到柔光玻璃 `pexiovGlass`（与 Dock 的回退一致）。
@MainActor
struct LiquidGlassBackground<S: Shape>: ViewModifier {
    let shape: S
    var interactive: Bool = false

    func body(content: Content) -> some View {
        content.background { background }
    }

    @ViewBuilder private var background: some View {
        if #available(iOS 26.0, *) {
            if interactive {
                Color.clear.glassEffect(.regular.interactive(), in: shape)
            } else {
                Color.clear.glassEffect(.regular, in: shape)
            }
        } else {
            Color.clear.pexiovGlass(shape)
        }
    }
}

@MainActor
extension View {
    func liquidGlass<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(LiquidGlassBackground(shape: shape, interactive: interactive))
    }
}

/// 玻璃圆钮（顶栏返回 / 搜索 / 收藏）。
@MainActor
struct GlassIconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 40
    var iconSize: CGFloat = 20
    var iconOffset: CGSize = .zero
    var onLongPress: (() -> Void)? = nil
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var pressed = false
    @State private var longPressHandled = false

    var body: some View {
        Button {
            if longPressHandled {
                longPressHandled = false
                return
            }
            Haptics.shared.impact(.light)
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .offset(x: iconOffset.width, y: iconOffset.height)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .pexiovGlass(Circle())
        .scaleEffect(pressed ? 0.94 : 1)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    guard let onLongPress else { return }
                    longPressHandled = true
                    Haptics.shared.impact(.medium)
                    onLongPress()
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        longPressHandled = false
                    }
                }
        )
        .accessibilityLabel(label)
    }
}
