import SwiftUI

/// REFERENCE SHEET KIT — the six owner sheets' shared primitives.
///
/// The settings kit (`GsSettingsKit`) is the hub's scale: 17pt group titles,
/// 15/12.5 rows, Material-sized switches. The six new sheets are denser. Their
/// ink, measured at 1.644 px/pt on the 393pt canvas:
///
///   page title    16.0 (Semibold)   page subtitle 10.5
///   group title   13.0              group caption 8.5–9.0
///   row title     10.0              row detail    8.0
///   one-line rows 45.0pt pitch      two-line rows 56.0pt pitch
///   switch        31×18, 16pt thumb
///
/// Composing the hub's 15pt rows here would make every sheet half again as
/// tall as its reference, which is why this kit exists rather than a flag on
/// the old one.
struct GsSheetKit {}

// MARK: - Measured type

enum GsSheetType {
    static func pageTitle() -> Font {
        .custom(Aero.productName(.semibold), size: 16, relativeTo: .headline)
    }
    static func pageSubtitle() -> Font {
        .custom(Aero.productName(.regular), size: 12, relativeTo: .caption)
    }
    static func groupTitle() -> Font {
        .custom(Aero.productName(.semibold), size: 13, relativeTo: .subheadline)
    }
    static func groupCaption() -> Font {
        .custom(Aero.productName(.regular), size: 11, relativeTo: .caption)
    }
    static func rowTitle() -> Font {
        .custom(Aero.productName(.medium), size: 14, relativeTo: .subheadline)
    }
    static func rowDetail() -> Font {
        .custom(Aero.productName(.regular), size: 12, relativeTo: .caption)
    }
    static func rowValue() -> Font {
        .custom(Aero.productName(.regular), size: 12, relativeTo: .caption)
    }
    static func tileTitle() -> Font {
        .custom(Aero.productName(.medium), size: 13, relativeTo: .subheadline)
    }
    static func tileCaption() -> Font {
        .custom(Aero.productName(.regular), size: 12, relativeTo: .caption)
    }
    static func button() -> Font {
        .custom(Aero.productName(.semibold), size: 12, relativeTo: .caption)
    }
    static func factRow() -> Font {
        .custom(Aero.productName(.regular), size: 12, relativeTo: .caption)
    }
}

// MARK: - Page + header

/// Dense page shell: pearl backdrop, 22pt inset, back well + 16pt title.
struct GsSheetPage<Content: View>: View {
    let title: String
    var subtitle: String?
    var onBack: (() -> Void)?
    var headerTrailing: (() -> AnyView)?
    /// The reference's navy ink; nil keeps the theme's.
    var inkColor: Color? = nil
    /// The clean warm canvas — no orb imagery behind these pages.
    var cleanBackdrop: Bool = false
    @ViewBuilder var content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack {
            GsSettingsBackdrop(clean: cleanBackdrop).allowsHitTesting(false)
            GeometryReader { viewport in
                let short = viewport.size.height < 440 ||
                    (viewport.size.height < 620 && dynamicTypeSize.isAccessibilitySize)
                VStack(spacing: 0) {
                    if !short { header }
                    ScrollView(showsIndicators: false) {
                        if short { header }
                        LazyVStack(alignment: .leading, spacing: 0) {
                            content()
                            Spacer(minLength: 28)
                        }
                        .padding(.horizontal, viewport.size.width < 300 ? 10 : 16)
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        Group {
            if headerTrailing != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        headingRow.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        headerTrailing?()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        headingRow
                        if let headerTrailing { headerTrailing() }
                    }
                }
            } else {
                headingRow
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var headingRow: some View {
        HStack(alignment: .center, spacing: 8) {
            if let onBack {
                Button(action: onBack) {
                    NexlyGlyph(name: "chevron-left", size: 20, color: Aero.text)
                        .frame(width: 44, height: 44)
                        .gsCapsuleGlass(.compactControl)
                        .contentShape(Circle())
                }
                .buttonStyle(KineticPressStyle())
                .accessibilityLabel("Back")
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(GsSheetType.pageTitle())
                    .foregroundStyle(inkColor ?? Aero.text)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(GsSheetType.pageSubtitle())
                        .foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// The sheet's section header: 13pt title, 9pt whisper, optional leading
/// glyph and an optional real trailing link.
struct GsSheetGroupHeader: View {
    let title: String
    var caption: String?
    var glyph: String?
    var onCaption: (() -> Void)?
    var trailing: AnyView?

    init(
        _ title: String,
        caption: String? = nil,
        glyph: String? = nil,
        onCaption: (() -> Void)? = nil,
        trailing: AnyView? = nil
    ) {
        self.title = title
        self.caption = caption
        self.glyph = glyph
        self.onCaption = onCaption
        self.trailing = trailing
    }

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
                        if let trailing { trailing }
                    }
                    stacked
                }
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 7)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading
            detail
            if let trailing { trailing }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        HStack(spacing: 6) {
            if let glyph {
                NexlyGlyph(name: glyph, size: 18, color: Aero.textSecondary)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(GsSheetType.groupTitle())
                .foregroundStyle(Aero.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var detail: some View {
        if let caption {
            if let onCaption {
                Button(action: onCaption) {
                    HStack(spacing: 4) {
                        Text(caption).font(GsSheetType.groupCaption())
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
                .accessibilityLabel(caption)
            } else {
                Text(caption)
                    .font(GsSheetType.groupCaption())
                    .foregroundStyle(Aero.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Switch

/// The sheet kit's switch, now drawn from the shared glass control.
///
/// What stood here was a 34×20 capsule with a flat peach gradient and a white
/// dot on it — the right SIZE and the wrong material. `GsGlassSwitch` keeps the
/// compact footprint and adds the part that was missing: the track is sunken
/// glass when off, and when on it is lit from inside by the accent and throws a
/// coloured halo onto the card. Every switch in the app is now the same object,
/// so a settings page and a sheet cannot drift apart again.
///
/// `onColors` is retained so the one call site that passed it still compiles; it
/// no longer has any effect, because a per-page ON tint is exactly the drift this
/// change removes — the switch lights with the reader's accent, everywhere.
struct GsSheetSwitch: View {
    @Binding var isOn: Bool
    var enabled: Bool = true
    var onColors: [Color]? = nil

    var body: some View {
        GsGlassSwitch(isOn: $isOn, enabled: enabled)
    }
}

// MARK: - Pills, dots, progress

struct GsTagPill: View {
    let text: String
    var tone: Color = Aero.success

    var body: some View {
        Text(text)
            .font(.custom(Aero.productName(.medium), size: 8.5, relativeTo: .caption2))
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(tone.opacity(0.13)))
    }
}

/// The header's glass filter control.
struct GsHeaderAction: View {
    let glyph: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            NexlyGlyph(name: glyph, size: 19, color: Aero.text)
                .frame(width: 44, height: 44)
                .gsCapsuleGlass(.compactControl)
                .contentShape(Circle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }
}

/// The provider rows' "...".
struct GsDotsButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            NexlyGlyph(name: "dots", size: 17, color: Aero.text)
                .frame(width: 32, height: 32)
                .gsCapsuleGlass(.compactControl)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }
}

struct GsProgressBar: View {
    /// nil = not countable; draws the empty track and no fill.
    let fraction: Double?
    var tone: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Aero.outline.opacity(0.30))
                if let fraction, fraction.isFinite, fraction > 0 {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tone.opacity(0.72), tone],
                                startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

/// The sheet's row: 10pt title, 8pt detail, 11pt of air above and below. The
/// 44/56pt heights are the mock's own pitch, not a guess.
struct GsSheetRow<Leading: View, Trailing: View>: View {
    let title: String
    var detail: String?
    /// A third line in the text column — the provider sheets draw their status
    /// pill under the scope, not in the trailing slot. Defaulted so no existing
    /// row changes height.
    var detailTrailing: AnyView? = nil
    /// A pill that belongs beside the title rather than in the trailing slot.
    /// The inbox's category tag is drawn inline in the mock; keeping it in the
    /// trailing column put it under the timestamp instead.
    var titleTrailing: AnyView? = nil
    var action: (() -> Void)?
    var showDivider: Bool = false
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
                let titleLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 5))
                titleLayout {
                    Text(title)
                        .font(GsSheetType.rowTitle())
                        .foregroundStyle(Aero.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let titleTrailing {
                        titleTrailing
                    }
                }
                if let detail {
                    Text(detail)
                        .font(GsSheetType.rowDetail())
                        .foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let detailTrailing {
                    Spacer().frame(height: 4)
                    detailTrailing
                }
            }
            Spacer(minLength: 0)
            }
            ZStack(alignment: .trailing) { trailing() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10.5)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if showDivider {
                Rectangle()
                    .fill(Aero.divider.opacity(0.85))
                    .frame(height: 1.0 / 3.0)
                    .padding(.leading, 50)
                    .padding(.trailing, 12)
            }
        }
    }
}

struct GsSheetToggle<Leading: View>: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    var enabled: Bool = true
    @Environment(\.isEnabled) private var environmentEnabled
    /// Forwarded to `GsSheetSwitch`; nil keeps the kit's peach ON track.
    var onColors: [Color]? = nil
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(spacing: 11) {
            leading()
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(GsSheetType.rowTitle())
                    .foregroundStyle(enabled ? Aero.text : Aero.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(GsSheetType.rowDetail())
                        .foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            GsSheetSwitch(isOn: $isOn, enabled: enabled, onColors: onColors)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10.5)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .onTapGesture {
            guard enabled && environmentEnabled else { return }
            isOn.toggle()
            GSHaptics.select()
        }
        .accessibilityRepresentation {
            Toggle(title, isOn: $isOn).toggleStyle(.switch).disabled(!enabled || !environmentEnabled)
        }
    }
}

// MARK: - Hero + tiles

private let gsHeroWash = [
    Color(red: 0.906, green: 0.859, blue: 0.984),
    Color(red: 0.976, green: 0.863, blue: 0.910),
    Color(red: 0.992, green: 0.910, blue: 0.847),
]

private let gsQuietWash = [
    Color(red: 0.937, green: 0.902, blue: 0.988),
    Color(red: 0.984, green: 0.914, blue: 0.945),
]

/// The pastel hero card, with the mock's white bloom in its upper-left third.
struct GsHeroCard<Content: View>: View {
    var quiet: Bool = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var settings = SettingsStore.shared
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if !settings.highContrast && contrast != .increased && !reduceTransparency {
                    RoundedRectangle(cornerRadius: 20).fill(
                        LinearGradient(colors: (quiet ? gsQuietWash : gsHeroWash).map {
                            $0.opacity(scheme == .dark ? 0.10 : 0.72)
                        }, startPoint: .leading, endPoint: .trailing))
                }
            }
            .gsGlass(.cardLight, corner: 20)
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

/// The mock's 3-up tile with its well, corner affordance and two-line caption.
struct GsSheetTile: View {
    enum Corner { case chevron, plus, bottomChevron, none }

    let title: String
    let caption: String
    var glyph: String?
    var tone: GsWellTone = .lilac
    var brandGlyph: String?
    var brandTint: Color?
    var corner: Corner = .chevron
    var centered: Bool = false
    var wellSize: CGFloat = 34
    var minHeight: CGFloat = 0
    /// Push the corner affordance to the card's bottom edge instead of letting
    /// it ride under the caption — the five "Available Integrations" tiles use
    /// it so their "+" marks share one baseline even when a caption wraps.
    var pinCorner: Bool = false
    var action: (() -> Void)?

    var body: some View {
        Group {
            if let action {
                Button(action: action) { tile }
                    .buttonStyle(KineticPressStyle())
                    .accessibilityLabel("\(title), \(caption)")
            } else {
                tile
            }
        }
    }

    private var tile: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 0) {
            HStack {
                if let brandGlyph {
                    GsBrandWell(glyph: brandGlyph, size: wellSize, tint: brandTint)
                } else if let glyph {
                    GsWellTile(glyph: glyph, tone: tone, size: wellSize)
                }
                if centered { Spacer(minLength: 0) }
                if !centered { Spacer(minLength: 0) }
                switch action == nil ? .none : corner {
                case .chevron:
                    NexlyGlyph(name: "chevron-right", size: 18, color: Aero.textSecondary)
                case .plus, .bottomChevron, .none:
                    EmptyView()
                }
            }
            Spacer().frame(height: centered ? 6 : 9)
            Text(title)
                .font(GsSheetType.tileTitle())
                .foregroundStyle(Aero.text)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(centered ? .center : .leading)
            Spacer().frame(height: 1)
            Text(caption)
                .font(GsSheetType.tileCaption())
                .foregroundStyle(Aero.textSecondary)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
            if action != nil && corner == .plus {
                if pinCorner {
                    Spacer(minLength: 0)
                } else {
                    Spacer().frame(height: 5)
                }
                NexlyGlyph(name: "plus", size: 19, color: Aero.text)
                    .frame(width: 30, height: 30)
                    .gsCapsuleGlass(.inlineLabel)
            }
            if action != nil && corner == .bottomChevron {
                Spacer().frame(height: 5)
                NexlyGlyph(name: "chevron-right", size: 18, color: Aero.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: action == nil ? minHeight : max(48, minHeight), alignment: centered ? .center : .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .gsGlass(.cardLight, corner: 16)
        .contentShape(Rectangle())
    }
}

/// A brand mark on white paper — the provider rows' slot.
struct GsBrandWell: View {
    let glyph: String
    var size: CGFloat = 34
    var tint: Color?

    var body: some View {
        NexlyGlyph(name: glyph, size: size * 0.56, color: tint ?? Aero.text)
            .frame(width: size, height: size)
            .gsGlass(.cardLight, corner: size * 0.30)
    }
}

// MARK: - Facts + compact button

struct GsFactRow: View {
    let label: String
    let value: String
    var labelWidth: CGFloat = 118

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                labelText.frame(minWidth: labelWidth, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                valueText.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 3) {
                labelText
                valueText
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private var labelText: some View {
        Text(label).font(GsSheetType.factRow()).foregroundStyle(Aero.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var valueText: some View {
        Text(value)
            .font(.custom(Aero.productName(.medium), size: 9.5, relativeTo: .caption2))
            .foregroundStyle(Aero.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The mock's white pill button inside a hero ("Manage Plan ›").
struct GsSheetPillButton: View {
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(label)
                    .font(GsSheetType.button())
                    .foregroundStyle(Aero.text)
                NexlyGlyph(name: "chevron-right", size: 17, color: Aero.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(minHeight: 44)
            .gsCapsuleGlass(.compactControl)
            .contentShape(Capsule())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }
}

/// A compact chevron in the trailing slot, matching Android's DefaultChevron.
struct GsSheetChevron: View {
    var body: some View {
        NexlyGlyph(name: "chevron-right", size: 18, color: Aero.textSecondary)
    }
}

extension View {
    /// A card at the sheet's 22 corner with the measured light glass role.
    func gsSheetCard(corner: CGFloat = 22) -> some View {
        self.gsGlass(.cardLight, corner: corner)
    }
}
