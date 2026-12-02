import SwiftUI

/**
 * AERUO KINETIC shared components — FROZEN API. All screens compose these.
 *
 * Task 86-e — High contrast: the components below that resolve `Aero.textMuted`
 * or `Aero.outline` carry an `hc` observation handle on `SettingsStore` and
 * touch `hc.highContrast` at the top of `body`, so a settings flip
 * re-evaluates the component and the computed tokens (DesignSystem.swift)
 * resolve afresh. Call-site shape is untouched.
 */

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title).font(Aero.title()).foregroundStyle(Aero.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(Aero.label())
                    .foregroundStyle(Aero.accent)
                    .buttonStyle(KineticPressStyle())
            }
        }
    }
}

// MARK: - Card

struct AeroCard<Content: View>: View {
    var action: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        Group {
            if let action {
                Button(action: action) {
                    cardBody
                }.buttonStyle(KineticPressStyle())
            } else {
                cardBody
            }
        }
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.s) {
            content()
        }
        .padding(Aero.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The shared glass material — iOS twin of Android RefCard's gsGlass(Card).
        // Material translucency + in-scatter veil + directional rim + warm shadow.
        .gsGlass(.card, corner: Aero.Radius.card)
    }
}

// MARK: - Chip

struct AeroChip: View {
    let text: String
    var selected: Bool = false
    var action: (() -> Void)? = nil

    @ViewBuilder
    var body: some View {
        if let action {
            Button(action: action) {
                label.contentShape(Capsule())
            }
            .buttonStyle(KineticPressStyle())
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        } else {
            // Status chips are not buttons and must not offer a dead tap.
            label
        }
    }

    private var label: some View {
        Text(text)
            .font(Aero.label())
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: action == nil ? 0 : 44)
            .background {
                if selected { Capsule().fill(Aero.accent) }
                else { Color.clear.gsCapsuleGlass(action == nil ? .inlineLabel : .compactControl) }
            }
            .foregroundStyle(selected ? Aero.onAccent : Aero.text)
    }
}

// MARK: - List row

struct AeroListRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing
    var action: (() -> Void)? = nil

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        Group {
            if let action {
                Button(action: action) { row }.buttonStyle(KineticPressStyle())
            } else {
                row
            }
        }
    }

    private var row: some View {
        HStack(spacing: Aero.Spacing.s + 4) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Aero.title()).foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle).font(Aero.caption()).foregroundStyle(Aero.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: action == nil ? 0 : 48)
        .gsGlass(.cardLight, corner: Aero.Radius.md)
        .contentShape(Rectangle())
    }
}

extension AeroListRow where Leading == DefaultLeading, Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.action = action
        self.leading = { DefaultLeading() }
        self.trailing = { EmptyView() }
    }
}

struct DefaultLeading: View {
    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        Image(systemName: "circle.fill")
            .foregroundStyle(Aero.outline)
            .font(.system(size: 8))
            .accessibilityHidden(true)
    }
}

// MARK: - Universal input bar

struct AeroInputBar: View {
    @Binding var text: String
    var placeholder: String = "Ask anything…"
    var action: (() -> Void)? = nil
    /// Exposed so parents can raise (or drop) the keyboard programmatically —
    /// ChatDetailView focuses the composer when a starter chip seeds the draft.
    var focus: FocusState<Bool>.Binding? = nil

    /// Search-field conventions: `.search` return key, no autocapitalisation,
    /// no autocorrect — visuals unchanged. Chat composers stay as they were.
    var searchField: Bool = false
    /// Return-key commit for search fields — defaults to retiring the
    /// keyboard, the behaviour a reader expects when they hit "search".
    var onCommit: (() -> Void)? = nil

    /// Streaming-chat variant (UI rebuild Step 4): while `busy`, the trailing
    /// slot renders a real stop control firing `onStop` instead of the send
    /// arrow — one composer, the send slot BECOMES Stop. The field itself
    /// stays live (drafts remain editable mid-stream); keyboard submit still
    /// routes to `action`, whose caller-side send gate is a no-op while a
    /// stream runs, so the return key can never stop a generation.
    var busy: Bool = false
    var onStop: (() -> Void)? = nil

    /// PHASE 5 (attachments-only sends): when true, the send slot stays
    /// enabled on an EMPTY draft — every attachment is `ready` and the server
    /// accepts empty content exactly when attachments ride along. The caller
    /// computes this from AttachmentStore; text sends keep the old gate.
    var allowEmptyText: Bool = false

    /// Returns are read at submit time: Enter-to-send fires the send closure
    /// only when the setting is on; when it is off the vertical-axis field's
    /// default applies — Return inserts a newline and nothing sends.
    private var enterToSend: Bool { SettingsStore.shared.enterToSend }

    /// High-contrast re-resolve handle (Task 86-e) — the input bar strokes
    /// `Aero.outline` around its capsule.
    @ObservedObject var hc = SettingsStore.shared

    @State private var lastSubmitAt = Date.distantPast
    @FocusState private var searchFieldFocused: Bool

    private var canCommit: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || allowEmptyText
    }

    var body: some View {
        let _ = hc.highContrast
        HStack(spacing: Aero.Spacing.s) {
            if searchField {
                Image(systemName: "magnifyingglass").foregroundStyle(Aero.textMuted)
            }
            field
            if busy, let onStop {
                // Send slot → Stop: always tappable (no text gate — stopping
                // must work with an empty composer).
                Button(action: onStop) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Aero.danger)
                        .frame(width: 44, height: 44)
                        .gsCapsuleGlass(.compactControl, metalEdge: false)
                        .contentShape(Circle())
                }
                .buttonStyle(KineticPressStyle())
                .accessibilityLabel("Stop generating")
            } else if let action {
                Button(action: action) {
                    Image(systemName: searchField ? "magnifyingglass" : "arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(canCommit ? Aero.text : Aero.textMuted)
                        .frame(width: 44, height: 44)
                        .gsCapsuleGlass(.compactControl)
                        .contentShape(Circle())
                        .opacity(canCommit ? 1 : 0.45)
                }
                .buttonStyle(KineticPressStyle())
                .disabled(!canCommit)
                .accessibilityLabel(searchField ? "Search" : "Send")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // FloatingControl glass — the composer hovers, so thinnest glass,
        // brightest rim (iOS twin of Android's ComposerRow gsGlass role).
        .gsCapsuleGlass(.floatingControl)
    }

    /// The send gate is the send button's gate, verbatim: non-empty text (or
    /// ready attachments via allowEmptyText), Enter-to-send on, and one send
    /// per keypress (in-flight guarding stays with the caller's send closure,
    /// exactly as before).
    private func submitFromKeyboard() {
        guard enterToSend, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || allowEmptyText else { return }
        let now = Date()
        guard now.timeIntervalSince(lastSubmitAt) > 0.15 else { return }
        lastSubmitAt = now
        action?()
    }

    @ViewBuilder
    private var field: some View {
        if searchField {
            TextField(placeholder, text: $text)
                .font(Aero.body())
                .foregroundStyle(Aero.text)
                .focused($searchFieldFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    if let onCommit { onCommit() }
                    searchFieldFocused = false
                }
        } else {
            TextField(placeholder, text: $text, axis: .vertical)
                .font(Aero.body())
                .foregroundStyle(Aero.text)
                .lineLimit(1...8)
                .submitLabel(.send)
                .onSubmit(submitFromKeyboard)
                .gsFocus(focus)
                .onChange(of: text) { newValue in
                    // Multi-line fields land Return as a trailing newline
                    // instead of calling onSubmit on some iOS builds — the
                    // newline is the submit signal when Enter-to-send is on.
                    // The 150 ms window makes an onSubmit+newline double fire
                    // (both paths for one keypress) a single send.
                    guard enterToSend, newValue.hasSuffix("\n") else { return }
                    text = String(newValue.dropLast())
                    submitFromKeyboard()
                }
        }
    }
}

/// Optional focus wiring — `.focused(_:)` needs a non-optional binding, so
/// the nil case (search bars without programmatic focus) passes through.
private struct GSFocusModifier: ViewModifier {
    let focus: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let focus {
            content.focused(focus)
        } else {
            content
        }
    }
}

private extension View {
    func gsFocus(_ focus: FocusState<Bool>.Binding?) -> some View {
        modifier(GSFocusModifier(focus: focus))
    }
}

// MARK: - States (part of the product)

struct EmptyStateView: View {
    let icon: String
    let title: String
    var message: String = ""
    /// Optional override. When nil the art is derived from the SF Symbol, so
    /// every empty state in the app gets the matching GS scene instead of a
    /// generic glyph.
    var art: GsArt? = nil

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    private var resolvedArt: GsArt {
        if let art = art { return art }
        switch icon {
        case "magnifyingglass": return .search
        case "archivebox": return .archive
        case "bell", "bell.badge": return .notifications
        case "wifi.slash", "icloud.slash": return .offline
        case "bookmark", "books.vertical", "book.closed": return .library
        case "waveform", "mic": return .voice
        case "lock", "lock.shield", "hand.raised": return .privacy
        case "exclamationmark.triangle", "exclamationmark.circle": return .error
        case "checkmark.circle", "checkmark.seal": return .success
        case "bubble.left.and.bubble.right", "bubble.left": return .conversation
        case "sparkles", "wand.and.stars": return .bloom
        default: return .bloom
        }
    }

    var body: some View {
        let _ = hc.highContrast
        VStack(spacing: Aero.Spacing.s) {
            GsArtwork(art: resolvedArt, size: 104, label: "\(title) illustration")
            Text(title).font(Aero.title()).foregroundStyle(Aero.text)
            if !message.isEmpty {
                Text(message)
                    .font(Aero.caption())
                    .foregroundStyle(Aero.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Aero.Spacing.l)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Aero.Spacing.xl)
    }
}

/// Aurora-pulsed loading — the AI is alive.
struct LoadingView: View {
    var label: String = "Thinking"
    @State private var phase: CGFloat = 0

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        VStack(spacing: Aero.Spacing.m) {
            LinearGradient(colors: Aero.aurora, startPoint: .leading, endPoint: .trailing)
                .frame(height: 8)
                .clipShape(RoundedRectangle(cornerRadius: Aero.Radius.card))
                .opacity(phase > 0.5 ? 1 : 0.45)
                .accessibilityHidden(true)
            Text(label).font(Aero.label()).foregroundStyle(Aero.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Aero.Spacing.l)
        .onAppear {
            // Reduce animations / Reduce motion: the pulse holds a static frame.
            guard !SettingsStore.shared.animationReduced else { return }
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                phase = 1
            }
        }
    }
}

struct ErrorStateView: View {
    let message: String
    var retry: () -> Void = {}

    @State private var announced = false

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        VStack(spacing: Aero.Spacing.s) {
            Text(message).font(Aero.body()).foregroundStyle(Aero.textMuted)
            Button("Try again", action: retry)
                .font(Aero.label())
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Aero.raisedSurface))
                .foregroundStyle(Aero.text)
                .buttonStyle(KineticPressStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Aero.Spacing.l)
        .onAppear {
            // One error tick per presentation — a fresh instance mounts for
            // every new failure, so retry → fail ticks again.
            guard !announced else { return }
            announced = true
            GSHaptics.error()
        }
    }
}

struct OfflineBanner: View {
    var isVisible: Bool

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        if isVisible {
            HStack(spacing: Aero.Spacing.s) {
                Image(systemName: "wifi.slash").font(.system(size: 12))
                Text("You're offline, changes will sync when you reconnect.")
                    .font(Aero.label())
            }
            .foregroundStyle(Aero.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            // Offline banner = a calm sunken well, no lift — the ember state
            // sits into the canvas rather than floating above it.
            .gsGlass(.sunken, corner: Aero.Radius.sm)
        }
    }
}

struct SkeletonBlock: View {
    var height: CGFloat = 64
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let active = scenePhase == .active && !reduceMotion && !settings.animationReduced
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !active)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate * .pi / 0.7
            let alpha = active ? 0.675 + 0.225 * sin(phase) : 0.65
            RoundedRectangle(cornerRadius: Aero.Radius.sm)
                .fill(Aero.raisedSurface.opacity(alpha))
                .frame(height: height)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Quick action tile

struct QuickActionTile: View {
    let label: String
    let icon: String
    var action: () -> Void = {}

    /// High-contrast re-resolve handle (Task 86-e).
    @ObservedObject var hc = SettingsStore.shared

    var body: some View {
        let _ = hc.highContrast
        Button(action: action) {
            VStack(spacing: Aero.Spacing.s) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundStyle(Aero.text)
                    .frame(width: 56, height: 56)
                    .gsGlass(.compactControl, corner: 18)
                Text(label)
                    .font(Aero.label())
                    .foregroundStyle(Aero.textMuted)
                    .lineLimit(1)
            }
        }
        .buttonStyle(KineticPressStyle())
    }
}

// MARK: - Aurora indicator (AI-active moments)

struct AuroraIndicator: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let active = scenePhase == .active && !reduceMotion && !settings.animationReduced
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !active)) { timeline in
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    let phase = (timeline.date.timeIntervalSinceReferenceDate - Double(i) * 0.18) * .pi / 0.6
                    let alpha = active ? 0.675 + 0.325 * sin(phase) : 0.65
                    Circle()
                        .fill(Aero.aurora[i % Aero.aurora.count])
                        .frame(width: 8, height: 8)
                        .opacity(alpha)
                }
            }
        }
        .accessibilityHidden(true)
    }
}


// MARK: - Button hierarchy (foundation primitives — Step 1)
//
// Primary → the one dominant action. Secondary → supporting. Tertiary →
// contextual text action. Destructive → irreversible operations only.
// Structured md corners — pills stay reserved for chips/status.

enum AeroButtonVariant {
    case primary, secondary, tertiary, destructive
}

struct AeroButton: View {
    let label: String
    let action: () -> Void
    var variant: AeroButtonVariant = .primary
    var compact: Bool = false
    var enabled: Bool = true
    var systemImage: String? = nil

    var body: some View {
        Button(action: action) {
            HStack(spacing: Aero.Spacing.s) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: compact ? 17 : 19, weight: .medium))
                }
                Text(label).font(Aero.button())
            }
            .padding(.horizontal, compact ? Aero.Spacing.control : Aero.Spacing.m)
            .frame(minHeight: 44)
            .background {
                if variant == .secondary && enabled {
                    Color.clear.gsGlass(.compactControl, corner: Aero.Radius.md)
                } else {
                    RoundedRectangle(cornerRadius: Aero.Radius.md).fill(backgroundFill)
                        .modifier(AeroOptionalBorder(shape: RoundedRectangle(cornerRadius: Aero.Radius.md),
                                                     border: borderColor, enabled: enabled))
                }
            }
            .contentShape(Rectangle())
            .foregroundStyle(foreground)
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(KineticPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var backgroundFill: Color {
        switch variant {
        case .primary: return Aero.accent
        case .secondary: return Aero.raisedSurface
        case .tertiary: return .clear
        case .destructive: return Aero.danger
        }
    }
    private var foreground: Color {
        switch variant {
        case .primary: return Aero.onAccent
        case .secondary: return Aero.text
        case .tertiary: return Aero.accent
        case .destructive: return Aero.onError
        }
    }
    private var borderColor: Color? {
        switch variant {
        case .secondary: return Aero.outline
        default: return nil
        }
    }
}

/// 44pt circular icon button (touch-target rule).
struct AeroIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void
    var variant: AeroButtonVariant = .secondary
    var enabled: Bool = true
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var environmentEnabled

    private var controlEnabled: Bool { enabled && environmentEnabled }
    private var usesGlass: Bool {
        variant == .secondary && controlEnabled
    }

    private var backgroundFill: Color {
        switch variant {
        case .primary: return Aero.accent
        case .secondary: return Aero.raisedSurface
        case .tertiary: return .clear
        case .destructive: return Aero.danger
        }
    }

    private var foreground: Color {
        switch variant {
        case .primary: return Aero.onAccent
        case .destructive: return Aero.onError
        case .secondary: return Aero.text
        case .tertiary: return Aero.textSecondary
        }
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .background {
                    if usesGlass {
                        Color.clear.gsCapsuleGlass(.compactControl)
                    } else {
                        Circle().fill(backgroundFill)
                            .modifier(AeroOptionalBorder(shape: Circle(), border: variant == .secondary ? Aero.outline : nil, enabled: enabled))
                    }
                }
                .contentShape(Circle())
                .foregroundStyle(foreground)
                .opacity(controlEnabled ? 1 : (settings.highContrast || contrast == .increased ? 0.75 : 0.45))
        }
        .buttonStyle(KineticPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Sheet shell (the one bottom-sheet language)
//
// Wrap the content of every .sheet / fullScreenCover: same grabber, surface,
// radius, padding and title treatment everywhere.

struct AeroSheetShell<Content: View>: View {
    var title: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            sheetContents.fixedSize(horizontal: false, vertical: true)
            ScrollView { sheetContents }
        }
        .gsOverlayGlass(corner: Aero.Radius.sheet)
    }

    private var sheetContents: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            Capsule()
                .fill(Aero.outlineStrong)
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, Aero.Spacing.s)
            if let title {
                Text(title)
                    .font(Aero.headline())
                    .foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
        }
        .padding(.horizontal, Aero.Spacing.l)
        .padding(.bottom, Aero.Spacing.l)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The material belongs to the viewport, not the scrolling content.
    }
}

// MARK: Edge states

/// Blank or whitespace-only titles (legacy rows, interrupted syncs, stray
/// server data) can never render as an empty line: every conversation title
/// surface funnels through this fallback.
func gsConversationTitle(_ raw: String?) -> String {
    let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? "Untitled chat" : trimmed
}

// MARK: - Choice tiles (reference: model source / reasoning effort)

/// The reference's choice tile: icon, title, one supporting line, a check when
/// selected. The reference uses this 3-up for reasoning effort and 2-up for
/// model source — tall tiles read faster than a stack of rows when the options
/// are few and mutually exclusive.
struct GsChoiceTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(selected ? Aero.accentStrong : Aero.text)
                        .frame(width: 36, height: 36)
                        .gsCapsuleGlass(.compactControl, metalEdge: !selected)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Aero.accent)
                    }
                }
                Text(title)
                    .font(Aero.label())
                    .foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(Aero.caption())
                    .foregroundStyle(Aero.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .gsGlass(.cardLight, corner: 18, metalEdge: !selected)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Aero.accentStrong.opacity(0.65), lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// A single component rim. Disabled controls retain their original outline.
private struct AeroOptionalBorder<S: InsettableShape>: ViewModifier {
    let shape: S
    let border: Color?
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if let border {
            if enabled { content.gsArgentComponentBorder(shape, fallback: border) }
            else { content.overlay(shape.strokeBorder(border, lineWidth: 1)) }
        } else { content }
    }
}
