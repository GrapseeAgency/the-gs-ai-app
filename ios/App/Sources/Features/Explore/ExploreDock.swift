import SwiftUI

/// The Explore page's floating dock — the reference mock's bottom bar:
/// a glass capsule carrying Home, the lit Explore pill, and Settings.
///
/// Overlay only. It does NOT rewrite the navigation contract: the
/// drawer stays the app's section switcher, Home pops the pushed path
/// back to the root, Settings is a plain push. The capsule wears the
/// measured `floatingControl` glass, which ships material-free on
/// purpose — Apple vibrancy moves every pixel under it (see
/// Theme/GlassMaterial.swift; the same law the Home dock obeys).
struct ExploreDock: View {
    // Required, not defaulted: a dock button that silently no-ops is the
    // dead-control class this repo keeps stamping out. ExploreView passes
    // the real routes; only the pill's scroll-to-top may take a no-op.
    var onOpenHome: () -> Void
    var onScrollToTop: () -> Void = {}
    var onOpenSettings: () -> Void

    /// The pill's ink is fixed deep brown in both mocks and on Home's
    /// Generate pill — the peach capsule never inverts with the scheme.
    private static let pillInk = Color(red: 0.29, green: 0.14, blue: 0.08)

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if !dynamicTypeSize.isAccessibilitySize {
                dockContents(compact: false).fixedSize(horizontal: true, vertical: false)
            }
            dockContents(compact: true).fixedSize(horizontal: true, vertical: false)
            ScrollView(.horizontal, showsIndicators: false) {
                dockContents(compact: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func dockContents(compact: Bool) -> some View {
        HStack(spacing: compact ? 4 : 14) {
            dockCircle(glyph: "home", label: "Home", action: onOpenHome)
            explorePill(compact: compact)
            dockCircle(glyph: "settings", label: "Settings", action: onOpenSettings)
        }
        .padding(compact ? 6 : 10)
        .gsCapsuleGlass(.floatingControl, metalEdge: false)
    }

    /// The mock's lit action: a peach capsule with the compass seated in
    /// a small white well, labelled, reading as the page you are on.
    private func explorePill(compact: Bool) -> some View {
        Button(action: onScrollToTop) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(.white.opacity(0.55))
                        .frame(width: 30, height: 30)
                    NexlyGlyph(name: "compass", size: 19, color: Self.pillInk)
                }
                if !compact {
                    Text("Explore")
                        .font(Aero.bodyMedium().weight(.semibold))
                        .foregroundStyle(Self.pillInk)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, compact ? 8 : 12)
            .frame(minWidth: 48, minHeight: 48)
            .background(
                Capsule().fill(
                    LinearGradient(
                        colors: [ExplorePalette.ctaTop, ExplorePalette.peach],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
            )
            .gsArgentComponentBorder(Capsule(), fallback: Color.white.opacity(0.85))
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel("Explore. Scrolls to top.")
    }

    private func dockCircle(glyph: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            NexlyGlyph(name: glyph, size: 20, color: Aero.text)
                .frame(width: 46, height: 46)
                .gsCapsuleGlass(.compactControl)
                .contentShape(Circle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }
}
