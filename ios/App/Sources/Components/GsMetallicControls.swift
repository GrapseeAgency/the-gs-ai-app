import MetalFxKit
import SwiftUI

/// The product's compact PRO chip, rendered by Libraries.dev's real
/// shader-driven MetalBadge instead of the former hand-painted gradient.
struct GsMetallicBadge: View {
    let label: String
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
        if settings.highContrast || contrast == .increased || reduceTransparency {
            Text(label.uppercased())
                .font(.custom(Aero.productName(.semibold), size: 10, relativeTo: .caption2))
                .foregroundStyle(Aero.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .gsCapsuleGlass(.compactControl)
        } else {
        MetalBadge(
            label.uppercased(),
            preset: .silver,
            theme: .auto,
            strength: 0.9,
            scale: 0.68,
            metalOpacity: 0.82,
            glow: 0.18,
            textColor: Color(red: 0.22, green: 0.26, blue: 0.30),
            paused: settings.animationReduced || settings.reduceMotion || reduceMotion || scenePhase != .active
        )
        }
        }
        .accessibilityLabel(label.uppercased() == "PRO" ? "Nexly Pro" : label)
    }
}

/// The stateful Auto control, backed by the upstream SwiftUI MetalFx ring.
/// The parent still owns the setting binding and Toggle accessibility role.
struct GsMetallicAutoControl: View {
    @Binding var isOn: Bool
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Button(action: toggle) {
            Group {
            if settings.highContrast || contrast == .increased || reduceTransparency {
                HStack(spacing: 6) {
                    Text("Auto")
                        .font(.custom(Aero.productName(.semibold), size: 11, relativeTo: .caption))
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .medium))
                }
                .foregroundStyle(Aero.text)
                .padding(.horizontal, 10)
                .frame(minHeight: 36)
                .gsCapsuleGlass(.compactControl)
            } else {
            MetalFx(
                variant: .button,
                preset: .silver,
                theme: .auto,
                strength: 0.88,
                innerShadow: true,
                paused: settings.animationReduced || settings.reduceMotion || reduceMotion || scenePhase != .active,
                tilt: false,
                source: .none
            ) {
                HStack(spacing: 5) {
                    Text("Auto")
                        .font(.custom(Aero.productName(.semibold), size: 11, relativeTo: .caption))
                        .textCase(.uppercase)
                    ZStack {
                        Circle().fill(Color.white.opacity(0.9))
                        Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 0.8)
                        if isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Color(red: 0.29, green: 0.34, blue: 0.40))
                        }
                    }
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                }
                .foregroundStyle(Color(red: 0.27, green: 0.32, blue: 0.38))
                .padding(.horizontal, 8)
                .frame(minWidth: 62, minHeight: 36)
            }
            }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityRepresentation {
            Toggle("Automatic reasoning", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }

    private func toggle() {
        withAnimation((settings.animationReduced || reduceMotion) ? nil : .spring(response: 0.28, dampingFraction: 0.62)) {
            isOn.toggle()
        }
        GSHaptics.select()
    }
}


/// The real Libraries.dev chromatic send ring. The enclosing Button owns
/// the action, accessibility label and press feedback; the shader is visual
/// only. No custom gradient or WebView is involved.
struct GsMetallicSendFace: View {
    var size: CGFloat = 40
    var enabled: Bool = true

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var motionAllowed: Bool {
        enabled && !reduceMotion && !settings.animationReduced &&
            !settings.reduceMotion && scenePhase == .active
    }

    var body: some View {
        Group {
        if settings.highContrast || contrast == .increased || reduceTransparency {
            Image(systemName: "arrow.up")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Aero.text)
                .frame(width: size, height: size)
                .gsCapsuleGlass(.compactControl)
        } else {
        MetalFx(
            variant: .circle,
            preset: .chromatic,
            theme: .auto,
            strength: enabled ? 0.9 : 0.35,
            innerShadow: true,
            paused: !motionAllowed,
            source: motionAllowed ? .tilt : .none
        ) {
            Image(systemName: "arrow.up")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.primary.opacity(enabled ? 1 : 0.5))
                .frame(width: size, height: size)
        }
        }
        }
        .accessibilityHidden(true)
    }
}
