import SwiftUI

/// "Start a New Chat" — docs/reference/pending/home-new-chat.png.
///
/// The screen a reader lands on before a conversation exists: the companion
/// header, the hero bloom, the composer, the six starting tools, the recent
/// chats and the way into Model Selection.
///
/// Every element is wired:
///  - the composer sends what is typed and writes the wire mode through
///    `ModelRouter`, so Auto Select and the effort control are read here;
///  - each tool chip seeds the composer with that tool's own prompt — the same
///    rule Explore uses, where only the trip planner has a screen of its own;
///  - the recent rows are the real active conversations, newest first, with
///    their real previews and times;
///  - "Explore AI Models" opens `ModelSelectionView`;
///  - the top-right control opens the drawer, because this page carries no dock
///    and an app with a drawer cannot ship without one way to reach it.
struct NewChatView: View {

    var onStartChat: (String, Bool) -> Void
    /// The composer's paperclip/image accessories: open the chat's attach flow.
    var onAttach: () -> Void = {}
    var onOpenConversation: (String) -> Void
    var onOpenAllChats: () -> Void
    var onOpenModels: () -> Void
    var onOpenMenu: () -> Void
    var onOpenExplore: () -> Void

    /// The reader's clock; the capture harness pins it so "2h ago" is stable.
    var now: Date = Date()

    @ObservedObject private var store = ConversationStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var recentLabelWidth: CGFloat = 148
    @State private var draft = ""
    @FocusState private var focused: Bool

    private struct Tool { let label, prompt, glyph: String; let tone: GsWellTone }
    private let tools: [Tool] = [
        Tool(label: "Web Search", prompt: "Search the web for ", glyph: "world", tone: .lilac),
        Tool(label: "Code", prompt: "Write code that ", glyph: "code", tone: .blue),
        Tool(label: "Write", prompt: "Help me write ", glyph: "pencil", tone: .peach),
        Tool(label: "Analyze", prompt: "Analyze this for me: ", glyph: "chart-bar", tone: .mint),
        Tool(label: "Image", prompt: "Create an image of ", glyph: "photo", tone: .rose),
    ]

    private var recent: [StoredConversation] {
        Array(store.conversations.filter { !$0.archived }.prefix(4))
    }

    var body: some View {
        ZStack {
            GsSettingsBackdrop().allowsHitTesting(false)
            GeometryReader { viewport in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    HStack {
                        Spacer()
                        BreathingArt(width: min(240, max(0, min(viewport.size.width, 720) - 32) * 0.47),
                                     breathDuration: 3.0, rotationDegrees: 1.0,
                                     lift: -2, startDelay: 0.1)
                        Spacer()
                    }
                    .padding(.top, 4)
                    VStack(spacing: 4) {
                        Text("Start a New Chat")
                            .font(Aero.specFont(22, .medium, relativeTo: .title2))
                            .foregroundStyle(Aero.text)
                        Text("Ask anything, get instant answers,\nor explore something new.")
                            .font(Aero.specFont(10.5, .regular, relativeTo: .caption))
                            .foregroundStyle(Aero.textTertiary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)

                    composer.padding(.top, 10)
                    toolGrid.padding(.top, 10)
                    recentHeader
                    recentList
                    modelEntry.padding(.top, 14)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            // The mock's brand mark: a white rounded-square tile carrying the
            // lilac lotus glyph — not the peach orb the home dashboard draws.
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(scheme == .dark ? 0.14 : 0.94))
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(scheme == .dark ? 0.22 : 0.95), lineWidth: 1)
                NexlyGlyph(name: "flower", size: 19, color: Aero.refAccent)
            }
            .frame(width: 34, height: 34)
            .shadow(color: Aero.refAccent.opacity(0.16), radius: 3, x: 0, y: 2)
            VStack(alignment: .leading, spacing: 0) {
                Text("Nexly")
                    .font(Aero.specFont(17, .medium, relativeTo: .headline))
                    .foregroundStyle(Aero.text)
                Text("Your AI companion.\nAlways.")
                    .font(Aero.specFont(9.5, .regular, relativeTo: .caption2))
                    .foregroundStyle(Aero.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onOpenMenu) {
                ZStack {
                    Circle().fill(.white.opacity(scheme == .dark ? 0.10 : 0.50))
                    NexlyGlyph(name: "user", size: 16, color: Aero.textSecondary)
                }
                .frame(width: 36, height: 36)
                .gsArgentComponentBorder(Circle(), fallback: Color.white.opacity(scheme == .dark ? 0.14 : 0.75))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open menu")
            .accessibilityIdentifier("new-chat-menu")
        }
        .padding(.top, 8)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .leading) {
                if draft.isEmpty {
                    Text("Type your message...")
                        .font(Aero.specFont(15, .regular, relativeTo: .body))
                        .foregroundStyle(Aero.textTertiary)
                }
                TextField("", text: $draft, axis: .vertical)
                    .font(Aero.specFont(15, .regular, relativeTo: .body))
                    .foregroundStyle(Aero.text)
                    // The caret is accent-tinted by default; this page reads the
                    // reference's lilac, not the chrome's peach.
                    .tint(Aero.refAccent)
                    .lineLimit(1...4)
                    .focused($focused)
                    .accessibilityIdentifier("new-chat-input")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                composerButton("paperclip", "Attach a file") { onAttach() }
                composerButton("photo", "Attach an image") { onAttach() }
                composerButton("sparkles", "Create", action: onOpenExplore)
                composerButton("dots", "More", action: onOpenExplore)
                sendControl
                }.fixedSize(horizontal: true, vertical: false)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                    composerButton("paperclip", "Attach a file") { onAttach() }
                    composerButton("photo", "Attach an image") { onAttach() }
                    composerButton("sparkles", "Create", action: onOpenExplore)
                    composerButton("dots", "More", action: onOpenExplore)
                    sendControl
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gsGlass(.cardLight, corner: 22)
    }

    private var sendControl: some View {
                Button(action: send) {
                    GsMetallicSendFace(
                        enabled: !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                }
                .buttonStyle(KineticPressStyle())
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
                .accessibilityIdentifier("new-chat-send")
    }

    private func composerButton(_ glyph: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            NexlyGlyph(name: glyph, size: 18, color: Aero.text)
                .frame(width: 36, height: 36)
                .gsCapsuleGlass(.compactControl)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }

    /// The send path's one decision. Written before navigating so the next
    /// reply is the mode the reader saw.
    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let mode = ModelRouter.modeForMessage(
            effort: settings.reasoningEffort,
            autoSelect: settings.autoSelectModel)
        settings.stageNewChatMode(mode)
        // Release the pre-chat field before pushing the auto-send destination.
        // Otherwise SwiftUI can carry this view's keyboard through navigation,
        // covering ChatDetailView's own composer after the first reply.
        focused = false
        draft = ""
        onStartChat(text, true)
    }

    // MARK: Tools

    private var toolGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 210 : 140), spacing: 7)], spacing: 7) {
            ForEach(tools, id: \.label) { tool in
                chip(tool.label, tool.glyph, tool.tone) { onStartChat(tool.prompt, false) }
            }
            chip("More", "layout-grid", .lilac, action: onOpenExplore)
        }
    }

    private func chip(_ label: String, _ glyph: String, _ tone: GsWellTone,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                GsWellTile(glyph: glyph, tone: tone, size: 24)
                Text(label)
                    .font(Aero.specFont(12, .regular, relativeTo: .caption))
                    .foregroundStyle(Aero.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            // The measured material, not a white tint: same glass as the
            // composer above, so a chip carries the lit rim and the interior
            // luminance fall the reference draws.
            .gsGlass(.cardLight, corner: 16)
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }

    // MARK: Recent

    private var recentHeader: some View {
        HStack {
            Text("Recent Chats")
                .font(Aero.specFont(13, .medium, relativeTo: .subheadline))
                .foregroundStyle(Aero.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onOpenAllChats) {
                HStack(spacing: 4) {
                    Text("View all")
                        .font(Aero.specFont(11, .regular, relativeTo: .caption))
                        .foregroundStyle(Aero.textTertiary)
                    NexlyGlyph(name: "arrow-right", size: 12, color: Aero.textTertiary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("View all")
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var recentList: some View {
        if recent.isEmpty {
            Text("No conversations yet — your first one starts above.")
                .font(Aero.specFont(11, .regular, relativeTo: .caption))
                .foregroundStyle(Aero.textTertiary)
                .padding(.vertical, 10)
        } else {
            VStack(spacing: 6) {
                ForEach(recent) { conversation in
                    Button { onOpenConversation(conversation.id) } label: {
                        HStack(spacing: 10) {
                            GsWellTile(glyph: glyph(for: conversation),
                                       tone: tone(for: conversation), size: 28)
                            GsMeasuredTrailingRow(minimumLabelWidth: recentLabelWidth) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(conversation.title.isEmpty ? "Untitled chat" : conversation.title)
                                    .font(Aero.specFont(13, .medium, relativeTo: .body))
                                    .foregroundStyle(Aero.text)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                                if let preview = store.lastMessage(for: conversation.id)?.content,
                                   !preview.isEmpty {
                                    Text(Self.preview(preview))
                                        .font(Aero.specFont(11, .regular, relativeTo: .caption))
                                        .foregroundStyle(Aero.textTertiary)
                                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                                }
                            }
                            Text(Self.timeLabel(conversation.updatedAt, now: now))
                                .font(Aero.specFont(11, .regular, relativeTo: .caption))
                                .foregroundStyle(Aero.textTertiary)
                            }
                            NexlyGlyph(name: "chevron-right", size: 13, color: Aero.textTertiary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .frame(minHeight: 44)
                        .gsGlass(.cardLight, corner: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("recent-row-\(conversation.id)")
                }
            }
        }
    }

    private var modelEntry: some View {
        Button(action: onOpenModels) {
            HStack(spacing: 10) {
                GsWellTile(glyph: "sparkles", tone: .lilac, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Explore AI Models")
                        .font(Aero.specFont(13, .medium, relativeTo: .body))
                        // The mock inks this entry in the accent, not the row ink.
                        .foregroundStyle(Aero.refAccent)
                    Text("Browse model profiles and save a preference.")
                        .font(Aero.specFont(11, .regular, relativeTo: .caption))
                        .foregroundStyle(Aero.textTertiary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                }
                Spacer(minLength: 8)
                NexlyGlyph(name: "chevron-right", size: 13, color: Aero.textTertiary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 18)
                .fill((scheme == .dark ? Aero.refAccentSoft.opacity(0.55) : GsWellTone.lilac.wash.opacity(0.55))))
            .gsArgentComponentBorder(RoundedRectangle(cornerRadius: 18), fallback: Color.white.opacity(scheme == .dark ? 0.12 : 0.62))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Explore AI Models")
        .accessibilityIdentifier("explore-models")
    }

    // MARK: Topic + formatting

    /// The same shipped classifier the drawer and Chat History use, so the rows
    /// carry the mock's variety from real titles. `DrawerTopic.icon` is the
    /// drawer's own vector name; the well draws Tabler names, so each topic is
    /// mapped to the equivalent glyph the catalogue ships.
    private func glyph(for conversation: StoredConversation) -> String {
        if conversation.pinned { return "bookmark" }
        switch DrawerTopic.topic(for: conversation.title) {
        case .science: return "atom"
        case .review: return "bulb"
        case .code: return "code"
        case .planner: return "code"
        case .data: return "chart-bar"
        case .money: return "currency-dollar"
        case .itinerary: return "plane"
        case .travel: return "plane"
        case .food: return "map"
        case .health: return "heart"
        case .learning: return "book"
        case .work: return "briefcase"
        case .website: return "sparkles"
        case .ideas: return "bulb"
        case .design: return "palette"
        case .writing: return "pencil"
        case .plan: return "sparkles"
        case .music: return "music"
        case .sport: return "trophy"
        case .home: return "home"
        case .shopping: return "shopping-bag"
        case .weather: return "cloud"
        case .security: return "lock"
        case .legal: return "scale"
        case .media: return "photo"
        case .chat: return "message-circle"
        }
    }

    private func tone(for conversation: StoredConversation) -> GsWellTone {
        switch DrawerTopic.topic(for: conversation.title) {
        case .code, .planner: return .blue
        case .data, .money, .review: return .mint
        case .travel, .itinerary: return .rose
        case .learning, .science: return .peach
        // Website — like every topic without a fixed tone — falls to lilac.
        default: return .lilac
        }
    }

    static func preview(_ raw: String, limit: Int = 70) -> String {
        let flattened = raw
            .replacingOccurrences(of: "[#*_`>\\[\\]]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.count > limit ? String(flattened.prefix(limit)).trimmingCharacters(in: .whitespaces) + "..." : flattened
    }

    /// The stored stamp is UTC ISO; the label is elapsed time, never canned.
    static func timeLabel(_ iso: String, now: Date) -> String {
        guard let then = ISO8601DateFormatter.fractional.date(from: iso)
                ?? ISO8601DateFormatter().date(from: iso) else { return "" }
        let delta = max(0, now.timeIntervalSince(then))
        let minutes = Int(delta / 60)
        let hours = Int(delta / 3600)
        let days = Int(delta / 86_400)
        if minutes < 1 { return "now" }
        if minutes < 60 { return "\(minutes)m ago" }
        if hours < 24 { return "\(hours)h ago" }
        if days < 7 { return "\(days)d ago" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d/M"
        return formatter.string(from: then)
    }
}

/// The idle breath and drift `AnimatedGsIllustration` gives the bitmap orbs,
/// carried by the drawn hero instead — the mock's lotus dome drawn from
/// primitives, breathing exactly like its siblings and honest to Reduce Motion.
private struct BreathingArt: View {
    let width: CGFloat
    var breathDuration: Double = 2.4
    var rotationDegrees: Double = 2.2
    var lift: CGFloat = -3
    var startDelay: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAlive = false

    var body: some View {
        Canvas { context, size in
            GsRefScenes.lotusOrb(&context, size)
        }
        .frame(width: width, height: width * (0.36 / 0.47))
        .accessibilityLabel("GS companion")
        .scaleEffect(reduceMotion ? 1 : (isAlive ? 1.035 : 1))
            .rotationEffect(.degrees(reduceMotion ? 0 : (isAlive ? rotationDegrees : 0)))
            .offset(y: reduceMotion ? 0 : (isAlive ? lift : 0))
            .animation(
                reduceMotion ? nil : .easeInOut(duration: breathDuration).delay(startDelay).repeatForever(autoreverses: true),
                value: isAlive)
            .onAppear {
                guard !reduceMotion else { return }
                isAlive = true
            }
    }
}

private extension ISO8601DateFormatter {
    static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}
