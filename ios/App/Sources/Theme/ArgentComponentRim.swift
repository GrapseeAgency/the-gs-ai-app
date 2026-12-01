import SwiftUI

/// ArgentUI v0.4.1 original reflection field, muted and fixed in place.
/// Component outline only: no halo, fill, idle animation or layout change.
private struct ArgentComponentRim<S: InsettableShape>: ViewModifier {
    let shape: S
    let enabled: Bool
    var overlayPanel: Bool = false
    var fallback: Color? = nil
    var preserveBorder: Bool = false
    var fallbackWidth: CGFloat = 1
    var compact: Bool = false
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(shape: S, enabled: Bool, fallback: Color? = nil, preserveBorder: Bool = false, fallbackWidth: CGFloat = 1, overlayPanel: Bool = false, compact: Bool = false) {
        self.shape = shape
        self.enabled = enabled
        self.overlayPanel = overlayPanel
        self.fallback = fallback
        self.preserveBorder = preserveBorder
        self.fallbackWidth = fallbackWidth
        self.compact = compact
    }

    func body(content: Content) -> some View {
        content.overlay {
            if enabled {
                GeometryReader { geo in
                    if !preserveBorder && !settings.highContrast && contrast != .increased && !reduceTransparency &&
                        gsArgentComponentSize(geo.size, overlayPanel: overlayPanel) {
                        rim(size: geo.size)
                    } else if let fallback {
                        shape.strokeBorder(fallback, lineWidth: fallbackWidth)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func rim(size: CGSize) -> some View {
        let dark = scheme == .dark
        let light: Float = compact ? (dark ? 0.96 : 0.98) : (dark ? 0.86 : 0.60)
        let shadow: Float = compact ? (dark ? 0.52 : 0.42) : (dark ? 0.58 : 0.35)
        let minAlpha: Float = compact ? (dark ? 0.12 : 0.10) : (dark ? 0.07 : 0.045)
        let maxAlpha: Float = compact ? (dark ? 0.62 : 0.48) : (dark ? 0.38 : 0.24)
        return shape.strokeBorder(Color.white, lineWidth: compact ? 1 : 0.75)
            .colorEffect(ShaderLibrary.gsArgentRim(
                .float2(Float(size.width), Float(size.height)),
                .float(3.4),
                .float3(light, light, light),
                .float3(shadow, shadow, shadow),
                .float(0),
                .float2(minAlpha, maxAlpha)
            ))
    }
}

func gsArgentComponentSize(_ size: CGSize, overlayPanel: Bool = false) -> Bool {
    guard size.width.isFinite, size.height.isFinite, size.width >= 16, size.height >= 16 else { return false }
    // Only explicitly marked transient panels use the larger tablet bounds.
    return overlayPanel
        ? size.width <= 2048 && size.height <= 2048
        : size.width <= 720 && size.height <= 320
}

extension View {
    func gsArgentComponentRim<S: InsettableShape>(_ shape: S, enabled: Bool = true, overlayPanel: Bool = false, compact: Bool = false) -> some View {
        modifier(ArgentComponentRim(shape: shape, enabled: enabled, overlayPanel: overlayPanel, compact: compact))
    }

    func gsArgentComponentBorder<S: InsettableShape>(_ shape: S, fallback: Color, preserveBorder: Bool = false, fallbackWidth: CGFloat = 1) -> some View {
        modifier(ArgentComponentRim(shape: shape, enabled: true, fallback: fallback, preserveBorder: preserveBorder, fallbackWidth: fallbackWidth))
    }
}
