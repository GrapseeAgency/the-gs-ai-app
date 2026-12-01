import SwiftUI

/// Model Selection — docs/reference/pending/model-selection-v2.png.
///
/// The reference's inventory, in its order: the four-tab capability bar, the
/// "Available Models" list with the Recommended card lit, the Reasoning Effort
/// control, the automatic reasoning row and the Continue action.
///
/// WHAT EACH CONTROL DOES (see `ModelRouter` for the rule):
///  - a tab filters the list by the capability the model declares;
///  - picking a card stores the model AND moves the effort chip to that model's
///    default, so the tap has a visible consequence;
///  - the effort control writes the wire mode the next reply uses;
///  - Automatic reasoning, when on, sends the server-supported `auto` mode;
///    when off, the selected effort maps to the wire mode. Provider model
///    selection remains server-side and uses the actual message and attachments.
struct ModelSelectionView: View {

    var onBack: () -> Void
    var onContinue: () -> Void

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tab = "all"
    /// Global y of the scroll content's top edge, probed every layout pass
    /// (see `bottomFillHeight`).
    @State private var contentTopY: CGFloat = 0

    private struct Tab { let id, label, glyph: String }
    private let tabs: [Tab] = [
        Tab(id: "all", label: "All", glyph: "sparkles"),
        Tab(id: "text", label: "Text", glyph: "message-dots"),
        Tab(id: "vision", label: "Vision", glyph: "eye"),
        Tab(id: "code", label: "Code", glyph: "code"),
    ]

    private var selected: GsModel { GsModel.byId(settings.preferredModel) }
    private var shown: [GsModel] {
        GsModel.allCases.filter { tab == "all" || $0.capabilities.contains(tab) }
    }

    var body: some View {
        GeometryReader { page in
            GsSettingsPage(
                title: "Model Selection",
                subtitle: "Save a model preference and set reasoning effort.",
                onBack: onBack,
                backGlyph: "arrow-left"
            ) {
                VStack(spacing: 0) {
                    tabBar
                    availableHeader
                    VStack(spacing: 7) {
                        ForEach(shown) { model in
                            modelCard(model)
                        }
                    }
                    Text("The model choice is saved as a preference; the GS server currently selects the model for each request.")
                        .font(.custom(Aero.productName(.regular), size: 8.5))
                        .foregroundStyle(Aero.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5)
                    reasoningBlock
                    Spacer(minLength: 0)
                    continueButton
                }
                .frame(minHeight: bottomFillHeight(page), alignment: .top)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: ContentTopKey.self,
                            value: geo.frame(in: .global).minY)
                    }
                )
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .onPreferenceChange(ContentTopKey.self) { contentTopY = $0 }
    }

    // MARK: Bottom anchor

    /// The reference ends with Continue just above the home indicator, but the
    /// shared shell (`GsSettingsPage`) scrolls its content, so on a tall screen
    /// the spare height collects as a blank band under the button. The content
    /// VStack therefore fills at least the scroll viewport minus the shell's
    /// own tail (the 28pt `Spacer(minLength:)` + 2pt top inset, both in
    /// GsSettingsKit.swift), and the spacer above Continue absorbs the rest.
    /// When the content is naturally taller — shorter screens, larger type —
    /// the minimum is inactive and the page scrolls exactly as before. The
    /// probe reading is only consumed while the content fits, which is also
    /// the only state where the scroll offset is zero and the reading is exact.
    private func bottomFillHeight(_ page: GeometryProxy) -> CGFloat {
        guard contentTopY > 0 else { return 0 }
        let viewport = page.frame(in: .global).maxY - (contentTopY - 2)
        return max(0, viewport - 30)
    }

    private struct ContentTopKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = nextValue()
        }
    }

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.id) { item in
                let active = item.id == tab
                Button { tab = item.id } label: {
                    VStack(spacing: 2) {
                        NexlyGlyph(name: item.glyph, size: 20,
                                   color: active ? Aero.accentStrong : Aero.text)
                            .frame(width: 34, height: 34)
                            .gsCapsuleGlass(.compactControl, metalEdge: !active)
                        Text(item.label)
                            .font(.custom(Aero.productName(active ? .semibold : .regular), size: 11, relativeTo: .caption))
                            .foregroundStyle(active ? Aero.refAccent : Aero.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .frame(minHeight: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 15)
                            .fill(active ? Aero.refAccentSoft : .clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15)
                            .strokeBorder(active ? Aero.refAccent.opacity(0.18) : .clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.label)
                .accessibilityAddTraits(active ? [.isSelected] : [])
                .accessibilityIdentifier("model-tab-\(item.id)")
            }
        }
        .padding(4)
        .gsGlass(.cardLight, corner: 18)
    }

    private var availableHeader: some View {
        HStack {
            Text("Available Models")
                .font(.custom(Aero.productName(.semibold), size: 13))
                .foregroundStyle(Aero.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            HStack(spacing: 4) {
                NexlyGlyph(name: "sparkles", size: 11, color: Aero.refAccent)
                Text("Recommended")
                    .font(.custom(Aero.productName(.regular), size: 9))
                    .foregroundStyle(Aero.refAccent)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 7)
    }

    // MARK: Model card

    private func modelCard(_ model: GsModel) -> some View {
        let isSelected = model == selected
        return Button { settings.applyPreferredModel(model.rawValue) } label: {
            HStack(alignment: .top, spacing: 11) {
                GsWellTile(glyph: model.glyph, tone: model.tone, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 7) {
                            modelTitle(model).fixedSize(horizontal: true, vertical: false)
                            if model == .pro { recommendedPill.fixedSize() }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            modelTitle(model)
                            if model == .pro { recommendedPill }
                        }
                    }
                    Text(model.detail)
                        .font(.custom(Aero.productName(.regular), size: 12, relativeTo: .footnote))
                        .foregroundStyle(Aero.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            ForEach(model.tagList, id: \.self) { tag in
                                modelTag(tag).fixedSize()
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(model.tagList, id: \.self) { tag in modelTag(tag) }
                        }
                    }
                    .padding(.top, 5)
                }
                Spacer(minLength: 8)
                radio(isSelected)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .gsGlass(.cardLight, corner: 20, metalEdge: !isSelected)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Aero.accentStrong.opacity(0.65), lineWidth: 1.2)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(model.title)
        .accessibilityHint(model.detail)
        .accessibilityIdentifier("model-card-\(model.rawValue)")
    }

    private func modelTitle(_ model: GsModel) -> some View {
        Text(model.title)
            .font(.custom(Aero.productName(.semibold), size: 13, relativeTo: .body))
            .foregroundStyle(Aero.text)
    }

    private var recommendedPill: some View {
        Text("Recommended")
            .font(.custom(Aero.productName(.medium), size: 10, relativeTo: .caption2))
            .foregroundStyle(Aero.accentStrong)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .gsCapsuleGlass(.cardLight, metalEdge: false)
    }

    private func modelTag(_ tag: String) -> some View {
        Text(tag)
            .font(.custom(Aero.productName(.regular), size: 10.5, relativeTo: .caption2))
            .foregroundStyle(Aero.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .gsGlass(.cardLight, corner: 7, metalEdge: false)
    }

    private func radio(_ isSelected: Bool) -> some View {
        ZStack {
            if isSelected {
                Circle().fill(Aero.accent)
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Aero.onAccent)
            } else {
                Color.clear.gsCapsuleGlass(.compactControl)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }

    // MARK: Effort + auto select

    private struct Effort { let id, label: String }
    private let efforts: [Effort] = [
        Effort(id: "minimal", label: "Minimal"),
        Effort(id: "low", label: "Low"),
        Effort(id: "standard", label: "Medium"),
        Effort(id: "high", label: "High"),
    ]

    private var reasoningBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                NexlyGlyph(name: "brain", size: 14, color: Aero.textSecondary)
                Text("Reasoning Effort")
                    .font(.custom(Aero.productName(.semibold), size: 13))
                    .foregroundStyle(Aero.text)
            }
            .padding(.top, 18)
            Text("Control how much time and thought the model spends on its response.")
                .font(.custom(Aero.productName(.regular), size: 9))
                .foregroundStyle(Aero.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
            effortSegments.padding(.top, 9)
            GsGroupCard {
                HStack(spacing: 11) {
                    AutoSelectTile(size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Automatic reasoning")
                            .font(.custom(Aero.productName(.medium), size: 13, relativeTo: .body))
                            .foregroundStyle(Aero.text)
                        Text("Send Auto reasoning mode; the GS server routes by message and attachment capability.")
                            .font(.custom(Aero.productName(.regular), size: 12, relativeTo: .footnote))
                            .foregroundStyle(Aero.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    GsMetallicAutoControl(isOn: Binding(
                        get: { settings.autoSelectModel },
                        set: { settings.autoSelectModel = $0 }))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
            }
            .padding(.top, 14)
        }
    }

    /// The mock's Auto Select glyph is a single four-point sparkle with a
    /// small filled dot to its upper left and a small ring at its lower right
    /// (model-selection-v2, Auto Select tile). No single Tabler glyph composes
    /// that — the sparkle-family candidates (sparkle, sparkle-2,
    /// sparkle-highlight, sparkles, sparkles-2, wand) were rendered from
    /// TablerIcons.ttf and none matches — so the tile composes the three marks
    /// from primitives inside the same wash circle GsWellTile paints. Offsets
    /// are measured off the mock: dot −6.0, −3.4pt and ring +5.6, +5.4pt from
    /// the tile center.
    private struct AutoSelectTile: View {
        let size: CGFloat

        private var tone: GsWellTone { .lilac }

        var body: some View {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.55), tone.wash],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                Circle()
                    .strokeBorder(.white.opacity(0.85), lineWidth: 1)
                NexlyGlyph(name: "sparkle", size: size * 0.46, color: tone.ink)
                    .offset(x: -1, y: 0)
                Circle()
                    .fill(tone.ink)
                    .frame(width: 3.2, height: 3.2)
                    .offset(x: -size * 0.176, y: -size * 0.100)
                Circle()
                    .strokeBorder(tone.ink, lineWidth: 1.4)
                    .frame(width: size * 0.162, height: size * 0.162)
                    .offset(x: size * 0.165, y: size * 0.159)
            }
            .frame(width: size, height: size)
            .shadow(color: tone.ink.opacity(0.16), radius: 3, x: 0, y: 2)
        }
    }

    private var effortSegments: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    HStack(spacing: 4) { ForEach(efforts.prefix(2), id: \.id) { effortButton($0) } }
                    HStack(spacing: 4) { ForEach(efforts.suffix(2), id: \.id) { effortButton($0) } }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        ForEach(efforts, id: \.id) { option in
                            effortButton(option)
                        }
                    }
                    VStack(spacing: 4) {
                        HStack(spacing: 4) { ForEach(efforts.prefix(2), id: \.id) { effortButton($0) } }
                        HStack(spacing: 4) { ForEach(efforts.suffix(2), id: \.id) { effortButton($0) } }
                    }
                }
            }
        }
        .padding(4)
        .gsGlass(.cardLight, corner: 22)
    }

    private func effortButton(_ option: Effort) -> some View {
        let active = ModelRouter.matchesEffort(settings.reasoningEffort, option.id)
        return Button { settings.applyReasoningEffort(option.id) } label: {
            Text(option.label)
                .font(.custom(Aero.productName(active ? .semibold : .regular), size: 12, relativeTo: .caption))
                .foregroundStyle(active ? Aero.onAccent : Aero.text)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if active { Capsule().fill(Aero.accent) }
                    else { Color.clear.gsCapsuleGlass(.compactControl) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .accessibilityIdentifier("effort-\(option.id)")
    }

    private var continueButton: some View {
        Button(action: onContinue) {
            HStack(spacing: 7) {
                NexlyGlyph(name: "sparkles", size: 18, color: Aero.onAccent)
                Text("Continue")
                    .font(.custom(Aero.productName(.semibold), size: 13, relativeTo: .body))
                    .foregroundStyle(Aero.onAccent)
                NexlyGlyph(name: "arrow-right", size: 18, color: Aero.onAccent)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(LinearGradient(
                    colors: [Aero.refAccent.opacity(0.78), Aero.refAccent],
                    startPoint: .leading, endPoint: .trailing))
            )
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel("Continue")
        .accessibilityIdentifier("model-continue")
        .padding(.top, 18)
    }
}

private extension GsModel {
    var tone: GsWellTone {
        switch self {
        case .pro: return .lilac
        case .lite: return .peach
        case .vision: return .blue
        case .code: return .mint
        }
    }

    var glyph: String {
        switch self {
        case .pro: return "sparkles"
        case .lite: return "leaf"
        case .vision: return "eye"
        case .code: return "code"
        }
    }

    var detail: String {
        switch self {
        case .pro: return "Our most capable model. Great for complex tasks, creative work and deep analysis."
        case .lite: return "Fast, efficient and perfect for everyday questions and quick tasks."
        case .vision: return "Advanced image understanding and multimodal capabilities."
        case .code: return "Specialized for programming, debugging and technical tasks."
        }
    }

    var tagList: [String] {
        switch self {
        case .pro: return ["Best for complex tasks", "Creative", "Balanced"]
        case .lite: return ["Fast", "Efficient", "Everyday"]
        case .vision: return ["Image", "Vision", "Multimodal"]
        case .code: return ["Coding", "Debugging", "Technical"]
        }
    }
}
