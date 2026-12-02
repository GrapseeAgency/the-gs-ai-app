import SwiftUI

/// SETTINGS KIT — the three Settings mocks' shared primitives, measured from
/// the committed references (docs/reference/settings/settings-geometry.json):
/// card inset 21.8pt · pastel wells 28–30pt · rows 52pt min with a 50pt-indented
/// hairline · section title 17 + right caption 12 · compact peach pills.
///
/// Additive on purpose: `AeroListRow`, `AeroCard` and `SectionHeader` are
/// FROZEN and structurally wrong for these mocks (each row paints its own
/// tile), and ~8 other screens compose them. The settings screens compose this
/// kit instead. Cards use `.cardLight` — the measured 45% role with NO
/// material: `.card`'s `.regularMaterial` is both the wrong fill and the
/// expensive path (three offscreen layers per card, backdrop re-sampled).
struct GsSettingsKit {}

// MARK: - Backdrop

/// The pearl field behind all three settings screens. Light keeps the authored
/// backdrop; dark falls back to the gradient + pearls rule the rest of the app
/// already obeys. New view on purpose: `ExploreView.swift` is pixel-gated and
/// must not be edited for reuse.
struct GsSettingsBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var settings = SettingsStore.shared
    /// The conversation pages' clean canvas: warm white, no orb imagery.
    var clean: Bool = false

    var body: some View {
        backdrop
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var backdrop: some View {
        if settings.highContrast || contrast == .increased || reduceTransparency || (clean && scheme == .dark) {
            Aero.background.ignoresSafeArea()
        } else if scheme == .dark {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 1, green: 0.70, blue: 0.43).opacity(0.30), Aero.background],
                    startPoint: .topLeading, endPoint: .center
                )
                PearlBackdrop()
            }
            .ignoresSafeArea()
        } else if clean {
            LinearGradient(
                colors: [Color(red: 1.0, green: 0.961, blue: 0.961),
                         Color(red: 0.996, green: 0.984, blue: 0.984)],
                startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        } else {
            // The mocks' screen interior is warmer than the shared home
            // backdrop: a peach light enters at the upper right and a rose
            // one breathes at the lower left. Two radial glows over the same
            // bitmap carry that without touching Home's own backdrop.
            ZStack {
                GeometryReader { geometry in
                    Image("GSHomeBackdrop")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .accessibilityHidden(true)
                RadialGradient(
                    colors: [Color(red: 1.0, green: 0.80, blue: 0.72).opacity(0.16), .clear],
                    center: UnitPoint(x: 0.86, y: 0.24), startRadius: 0, endRadius: 460
                )
                RadialGradient(
                    colors: [Color(red: 0.99, green: 0.76, blue: 0.84).opacity(0.11), .clear],
                    center: UnitPoint(x: 0.10, y: 0.86), startRadius: 0, endRadius: 420
                )
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Page header

/// Back well + title + subtitle, laid out like the mocks: a 36pt glass circle
/// at the leading edge, then the title block offset 62pt from that edge.
/// `backGlyph` defaults to the shell-wide chevron; pages whose reference draws
/// a full arrow (model-selection-v2) pass "arrow-left" without touching the
/// other pages' rendering.
struct GsSettingsHeader: View {
    let title: String
    var subtitle: String?
    var onBack: (() -> Void)?
    var backGlyph: String = "chevron-left"

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if let onBack {
                Button(action: onBack) {
                    NexlyGlyph(name: backGlyph, size: 20, color: Aero.text)
                        .frame(width: 44, height: 44)
                        .gsCapsuleGlass(.compactControl)
                        .contentShape(Circle())
                }
                .buttonStyle(KineticPressStyle())
                .accessibilityLabel("Back")
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.custom(Aero.productName(.semibold), size: 18, relativeTo: .title3))
                    .foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.custom(Aero.productName(.regular), size: 12.5, relativeTo: .caption))
                        .foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}

// MARK: - Section head

/// Section title with the mock's right-aligned whisper caption.
struct GsGroupHeader: View {
    let title: String
    var caption: String?
    /// Turns the caption into a destination ("View all →"). A caption with no
    /// action is a label; one with an action is the only way to reach a page
    /// the group only previews.
    var action: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        heading.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        detail.fixedSize(horizontal: true, vertical: false)
                    }
                    stacked
                }
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading
            detail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        Text(title)
            .font(.custom(Aero.productName(.semibold), size: 17, relativeTo: .headline))
            .foregroundStyle(Aero.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var detail: some View {
        if let caption {
            if let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(caption).font(Aero.caption())
                            .fixedSize(horizontal: false, vertical: true)
                        NexlyGlyph(name: "arrow-right", size: 17, color: Aero.textSecondary)
                    }
                    .foregroundStyle(Aero.text)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .gsCapsuleGlass(.compactControl)
                    .contentShape(Capsule())
                }
                .buttonStyle(KineticPressStyle())
            } else {
                Text(caption)
                    .font(Aero.caption())
                    .foregroundStyle(Aero.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Card + rows

/// One grouped glass card. Rows carry their own bottom hairline so the mock's
/// internal separators survive any content shape (pass `showDivider: false`
/// on the last row).
struct GsGroupCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(GsGroupCardGlass())
    }
}

private struct GsGroupCardGlass: ViewModifier {
    func body(content: Content) -> some View {
        content.gsGlass(.cardLight, corner: 22)
    }
}

/// The mock's row: leading well slot, title + detail, trailing slot.
///
/// The numbers are `settings-geometry.json`'s `row`: 15pt title, 12.5pt detail,
/// 1pt between them, 5.5pt above and below — the measured **43.5pt pitch** once
/// the hairline is counted. The first pass shipped 52pt rows with `Aero.caption`
/// detail, a 54.7pt pitch that made every four-row card 44pt taller than the
/// mock. Android's `RefNavRow` carries the same numbers.
struct GsSettingsRow<Leading: View, Trailing: View>: View {
    let title: String
    var detail: String?
    var showDivider: Bool = true
    var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @ScaledMetric(relativeTo: .body) private var minimumLabelWidth: CGFloat = 148
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Group {
            if let action {
                Button(action: action) { row }
                    .buttonStyle(KineticPressStyle())
                    .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
            } else {
                row
            }
        }
    }

    private var row: some View {
        GsMeasuredTrailingRow(minimumLabelWidth: minimumLabelWidth * max(1, GSAccessibilityFlags.shared.fontScale),
            direction: layoutDirection) {
            HStack(spacing: 11) {
            leading()
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.custom(Aero.productName(.medium), size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(.custom(Aero.productName(.regular), size: 12.5, relativeTo: .caption))
                        .foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            }
            ZStack(alignment: .trailing) { trailing() }
        }
        .padding(.horizontal, 12)
        // 4.25 rather than Android's 5.5 because SwiftUI's Text carries the
        // font's own line box (15pt -> ~18, 12.5pt -> ~15) instead of the mock's
        // 17/13.5; both rows then measure 42.5 and the 43.5 pitch is the same
        // on both platforms, which is the number the reference fixes.
        .padding(.vertical, 4.25)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if showDivider {
                // The mock's hairline is a whisper: 1.2-1.8 L below the card.
                // `Aero.divider` is #EEEEEF, ~2 L under this fill, so it keeps a
                // high alpha to land in that band; Android's warmer #F7E7DF
                // needs 0.35 to land on the same 1.5-2 L.
                Rectangle()
                    .fill(Aero.divider.opacity(0.85))
                    .frame(height: 1.0 / 3.0)
                    .padding(.leading, 50)
                    .padding(.trailing, 12)
            }
        }
    }
}

// MARK: - Wells, pills, strips

enum GsWellTone: Hashable {
    case peach, rose, lilac, blue, mint

    var wash: Color {
        switch self {
        case .peach: return Color(red: 0.992, green: 0.910, blue: 0.855)
        case .rose: return Color(red: 0.984, green: 0.878, blue: 0.902)
        case .lilac: return Color(red: 0.929, green: 0.914, blue: 0.996)
        case .blue: return Color(red: 0.867, green: 0.922, blue: 0.988)
        case .mint: return Color(red: 0.867, green: 0.953, blue: 0.902)
        }
    }

    var ink: Color {
        switch self {
        case .peach: return Color(red: 0.722, green: 0.361, blue: 0.071)
        case .rose: return Color(red: 0.769, green: 0.200, blue: 0.400)
        case .lilac: return Color(red: 0.353, green: 0.314, blue: 0.839)
        case .blue: return Color(red: 0.086, green: 0.388, blue: 0.769)
        case .mint: return Color(red: 0.090, green: 0.478, blue: 0.314)
        }
    }
}

/// The 28–30pt pale circle beside a settings row.
struct GsWellTile: View {
    let glyph: String
    let tone: GsWellTone
    var size: CGFloat = 30
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var settings = SettingsStore.shared

    private var dark: Bool { scheme == .dark }
    private var opaque: Bool { settings.highContrast || contrast == .increased || reduceTransparency }

    var body: some View {
        let top = opaque ? Aero.raisedSurface : (dark ? tone.ink.opacity(0.30) : Color.white.opacity(0.70))
        let bottom = opaque ? Aero.raisedSurface : tone.wash.opacity(dark ? 0.12 : 0.88)
        let ink = opaque ? Aero.text : (dark ? tone.wash : tone.ink)
        let rim = opaque ? Aero.text : Color.white
        ZStack {
            Circle().fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(LinearGradient(colors: [
                rim.opacity(opaque ? 0.85 : (dark ? 0.36 : 0.95)),
                rim.opacity(opaque ? 0.85 : (dark ? 0.12 : 0.45))
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            NexlyGlyph(name: glyph, size: size * 0.58, color: ink)
        }
        .frame(width: size, height: size)
        .shadow(color: opaque ? .clear : tone.ink.opacity(0.12), radius: opaque ? 0 : 2, x: 0, y: 1)
        .accessibilityHidden(true)
    }
}

/// The compact inline pill ("Upgrade →", "Manage →").
struct GsInlinePill: View {
    let label: String
    var trailingGlyph: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.custom(Aero.productName(.semibold), size: 12, relativeTo: .caption))
                    .foregroundStyle(Aero.text)
                if let trailingGlyph {
                    NexlyGlyph(name: trailingGlyph, size: 17, color: Aero.accentStrong)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .gsCapsuleGlass(.compactControl)
            .contentShape(Capsule())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }
}

/// One cell of the memory screen's four-up capability strip.
struct GsStripTile: Identifiable {
    let id: String
    let glyph: String
    let tone: GsWellTone
    let title: String
    let caption: String
}

/// Equal columns with vertical hairlines between them.
struct GsTileStrip: View {
    let tiles: [GsStripTile]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 132 : 72),
                                     spacing: 6)], alignment: .center, spacing: 6) {
            ForEach(tiles) { tile in
                VStack(spacing: 5) {
                    GsWellTile(glyph: tile.glyph, tone: tile.tone, size: 36)
                    Text(tile.title)
                        .font(.custom(Aero.productName(.semibold), size: 12, relativeTo: .caption))
                        .foregroundStyle(Aero.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tile.caption)
                        .font(.custom(Aero.productName(.regular), size: 11, relativeTo: .caption2))
                        .foregroundStyle(Aero.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// The quiet info card that closes Profile & Preferences and Memory.
struct GsInfoCard: View {
    let text: String
    var glyph: String = "sparkles"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            NexlyGlyph(name: glyph, size: 20, color: Aero.accentStrong)
            Text(text)
                .font(.custom(Aero.productName(.regular), size: 11.5, relativeTo: .caption))
                .foregroundStyle(Aero.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .gsGlass(.cardLight, corner: 20)
    }
}

// MARK: - Shared page frame

/// The three screens' common shell: pearl backdrop, header, scrolling content
/// in a LazyVStack so glass-card cost stays viewport-bounded.
struct GsSettingsPage<Content: View>: View {
    let title: String
    var subtitle: String?
    var onBack: (() -> Void)?
    var backGlyph: String = "chevron-left"
    var fillViewport: Bool = false
    @ViewBuilder var content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack {
            GsSettingsBackdrop().allowsHitTesting(false)
            GeometryReader { viewport in
                let short = viewport.size.height < 440 ||
                    (viewport.size.height < 620 && dynamicTypeSize.isAccessibilitySize)
                VStack(spacing: 0) {
                    if !short { pageHeader }
                    if fillViewport && !short {
                        GeometryReader { bodyViewport in
                            scrollContent(minHeight: max(0, bodyViewport.size.height - 30))
                        }
                    } else {
                        scrollContent(includeHeader: short)
                    }
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var pageHeader: some View {
        GsSettingsHeader(title: title, subtitle: subtitle, onBack: onBack, backGlyph: backGlyph)
    }

    private func scrollContent(minHeight: CGFloat? = nil, includeHeader: Bool = false) -> some View {
        ScrollView(showsIndicators: false) {
            if includeHeader { pageHeader }
            LazyVStack(alignment: .leading, spacing: 0) {
                if let minHeight {
                    content().frame(minHeight: minHeight, alignment: .topLeading)
                } else {
                    content()
                }
                Spacer(minLength: 28)
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Detail pages

/// Every settings surface the hub's rows reach: Appearance (which also carries
/// Accessibility), Chat, Language, Accessibility and About. The six owner sheets
/// have their own routes; the legacy AI/Security/Notifications sections were
/// unreachable and are gone.
enum SettingsSectionID: String, Hashable, CaseIterable {
    case appearance, chat, language, accessibility, about

    var title: String {
        switch self {
        case .appearance: return "Appearance"
        case .chat: return "Chat"
        case .language: return "Language"
        case .accessibility: return "Accessibility"
        case .about: return "About Nexly"
        }
    }

    var subtitle: String {
        switch self {
        case .appearance: return "Theme and display"
        case .chat: return "How new chats behave"
        case .language: return "Choose your preferred language"
        case .accessibility: return "High contrast, larger text, calmer motion"
        case .about: return "Version, terms and support"
        }
    }
}

/// A detail page's scaffold: the same header/back/backdrop shell as the hub.
struct SettingsDetailPage<Content: View>: View {
    let section: SettingsSectionID
    var onBack: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        GsSettingsPage(title: section.title, subtitle: section.subtitle, onBack: onBack) {
            content()
        }
    }
}


/// Shared measured layout for the two parts of a settings row. Ordinary
/// chevrons stay beside the label; wide values or actions move beneath it
/// when necessary. Layout changes do not replace the underlying controls.
struct GsMeasuredTrailingRow: Layout {
    var minimumLabelWidth: CGFloat = 148
    var gap: CGFloat = 8
    var direction: LayoutDirection = .leftToRight

    private struct Plan {
        let head: CGSize
        let tail: CGSize
        let width: CGFloat
        let stacked: Bool
        let spacing: CGFloat
        var height: CGFloat { stacked ? head.height + spacing + tail.height : max(head.height, tail.height) }
    }

    private func plan(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Plan {
        let idealTail = subviews[1].sizeThatFits(.unspecified)
        let idealHead = subviews[0].sizeThatFits(.unspecified)
        let spacing = idealTail.width > 0 || idealTail.height > 0 ? gap : 0
        let natural = idealHead.width + spacing + idealTail.width
        let width = max(0, proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural)
        let tailWidth = min(width, max(0, idealTail.width))
        let tail = subviews[1].sizeThatFits(ProposedViewSize(width: tailWidth, height: nil))
        let stacked = width - tail.width - spacing < min(minimumLabelWidth, width)
        let available = stacked ? width : max(0, width - tail.width - spacing)
        let head = subviews[0].sizeThatFits(ProposedViewSize(width: available, height: nil))
        return Plan(head: head, tail: tail, width: width, stacked: stacked, spacing: spacing)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let p = plan(proposal, subviews)
        return CGSize(width: p.width, height: p.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let p = plan(ProposedViewSize(width: bounds.width, height: nil), subviews)
        let headX = direction == .leftToRight ? bounds.minX : bounds.maxX - p.head.width
        let tailX = direction == .leftToRight ? bounds.maxX - p.tail.width : bounds.minX
        let headY = p.stacked ? bounds.minY : bounds.midY - p.head.height / 2
        let tailY = p.stacked ? bounds.minY + p.head.height + p.spacing : bounds.midY - p.tail.height / 2
        subviews[0].place(at: CGPoint(x: headX, y: headY), anchor: .topLeading,
            proposal: ProposedViewSize(width: p.head.width, height: p.head.height))
        subviews[1].place(at: CGPoint(x: tailX, y: tailY), anchor: .topLeading,
            proposal: ProposedViewSize(width: p.tail.width, height: p.tail.height))
    }
}
