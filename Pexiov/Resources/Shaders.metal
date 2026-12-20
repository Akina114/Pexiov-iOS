#include <metal_stdlib>
using namespace metal;

// SwiftUI distortionEffect：拖动液态底栏滑块时的果冻拉伸 / 回弹。
// 参数：position（SwiftUI 自动传入）、组件宽高、拖动位移量、按压进度（0..1）。
[[ stitchable ]] float2 jellyStretch(float2 position, float width, float height, float amount, float progress) {
    if (progress <= 0.001f || fabs(amount) <= 0.001f) {
        return position;
    }
    float2 center = float2(width * 0.5f, height * 0.5f);
    float2 p = position - center;
    float halfW = max(width * 0.5f, 1.0f);
    float halfH = max(height * 0.5f, 1.0f);
    float nx = clamp(p.x / halfW, -1.0f, 1.0f);
    float ny = clamp(p.y / halfH, -1.0f, 1.0f);

    // 沿拖动方向拉伸边缘，垂直方向轻微收束：像软胶囊被拖着走。
    float pinch = 1.0f - 0.16f * progress * nx * nx;
    float wave = amount * progress * nx * (1.0f - nx * nx);
    float ripple = 0.03f * progress * sin(nx * 6.2831853f) * halfH;
    float2 q = float2(p.x + wave, p.y * pinch + ripple * ny * ny);
    return center + q;
}
