import SwiftUI

/**
 * Warm consumer workspace shell navigation. The CONVERSATION WORKSPACE is the
 * root: opening the app lands directly in the AI workspace (a fresh
 * conversation is simply the empty state of that same surface). There is no
 * Home launcher and no separate "New chat" page — the drawer swaps content
 * inside one continuous shell, and "New chat" resets the workspace in place
 * (stack emptied + workspace re-seeded via [Router.resetWorkspace]).
 */

enum AeroRoute: Hashable {
    case chat(String?)                 // nil = new chat
    /// Opens a NEW chat with the prompt seeded into the composer (never
    /// auto-sent) — Explore prompts, Create tiles, Library "Continue",
    /// Assistant starters, Voice handoff consumers that expect a draft.
    case chatPrefill(String)
    /// Phase 2 routing contract (Android twin: `chat(null, prompt, autoSend)`):
    /// opens a NEW chat and immediately sends the prompt on appear. PHASE 5
    /// note: Voice's "Send to chat" now uses .chatPrefill (§10 harmonization
    /// — seed the draft, never auto-send). The pre-chat page's send button is
    /// this case's pusher.
    case chatAutoSend(String)
    /// The pre-chat page's paperclip/image accessories (Android twin:
    /// `chat(null, attach = true)`): a NEW chat with its real attach sheet up.
    case chatAttach
    case settings
    case notifications
    /// One notice, opened from the inbox (Android: `NOTIFICATION_DETAIL`).
    /// The inbox used to answer a tap with a `.sheet`.
    case notificationDetail(Double)
    /// One help article (Android: `HELP_ARTICLE`) — the answer, its steps and
    /// the two ways to reach a person, instead of a clipped sheet.
    case helpArticle(String)
    /// One Creative Collection (Android: `EXPLORE_COLLECTION`). A collection
    /// card used to open the mixed Discover catalogue.
    case collection(String)
    /// One tool, explained (Android: `EXPLORE_TOOL`). Every Explore, Discover
    /// and collection card lands here before it starts a conversation.
    case tool(String)
    /// Tone, detail level and language (Android: `SETTINGS_RESPONSE_STYLE`).
    case responseStyle
    /// User-selectable assistant avatar shared by every conversation.
    case assistantAvatar
    /// Interests and the pinned tools (Android: `SETTINGS_PROFILE_PREFS`) —
    /// the two Profile rows that used to be static text with no editor.
    case profilePersonalization
    /// Saved Library (Android: `LIBRARY`) — every row `saveToLibrary` has ever
    /// written. Saving used to be a one-way door: the rows were stored,
    /// exported and cleared, but never shown.
    case library
    /// One saved item, at full length (Android: `LIBRARY_ITEM`). The list
    /// truncates at 72 characters.
    case libraryItem(String)
    /// The six owner sheets (docs/reference/pending): settings alerts, the
    /// inbox's settings destination, account security, the plan, support and
    /// integrations. One case each so the drawer/hub can reach them without a
    /// settings-section detour.
    case notificationsAlerts
    case privacyDataControls
    /// The owner of Privacy's Export, Retention and Delete rows.
    case dataExportAccountDeletion
    case accountSecurity
    case subscriptionUsage
    case helpSupport
    case connectedApps
    /// Local stereo voice-position sensing; Talk/dictation remains a separate route.
    case voicePosition
    case voice
    case chatArchive
    case chatSearch
    /// "Start a New Chat" — the pre-chat page (home-new-chat.png). It owns the
    /// composer, the six starting tools, the recent list and the model entry,
    /// so a conversation begins here rather than on a blank transcript.
    case newChat
    /// Model Selection (model-selection-v2.png) — the picker the pre-chat page
    /// opens, distinct from the Settings AI page's model details.
    case modelPicker
    /// Model Centre — the three-tier model browser the pre-chat page's
    /// "Explore AI Models" card opens. Picking a tier member writes the same
    /// UserDefaults key the chat send path reads; the spec-sheet comparison
    /// (`modelCompare`) is demoted to the Advanced section.
    case modelCentre
    /// Compare models — the side-by-side spec sheet, reachable only from the
    /// Model Centre's Advanced section.
    case modelCompare
    /// Model Selection & Reasoning Effort. Its own case so the settings hub
    /// reaches it in one hop, like Android's `SETTINGS_AI` row — the Chat
    /// page's "AI Intelligence" link keeps working through its NavigationLink.
    case modelSelection
    /// Voice & Speech — the iOS twin of Android's `SETTINGS_VOICE` page.
    case voiceSettings
    /// Voice & Speech → Speech engine (`SETTINGS_VOICE_ENGINE` on Android).
    case speechEngine
    /// About → Open-source licences (`SETTINGS_LICENCES` on Android).
    case licences
    case travelAgent
    case explore
    case discover
    /// One settings detail page (the hub's rows). Keeps the five mock
    /// destinations AND the four surfaces the mock does not name reachable
    /// through a single case instead of nine ad-hoc routes.
    case settingsSection(SettingsSectionID)
    case memory

    // Section roots — reached from the drawer. The drawer stays the app's
    // section switcher; the one exception is the Explore page's reference
    // mock, which paints its own floating dock (ExploreDock) as a
    // page-scoped overlay — Home pops this path, Settings pushes onto it.
    case chats
    case profile
    case billing
}

/// Programmatic navigation: any view — including one inside a sheet — can
/// append a route without a NavigationLink in reach. Classic ObservableObject
/// per the project's iOS baseline (the modern observation macro is banned).
final class Router: ObservableObject {
    @Published var path: [AeroRoute] = []
    /// Bumped by every workspace reset ("New chat"). RootView keys the root
    /// ChatDetailView on it, so the fresh state is a genuinely new surface —
    /// no stale draft, transcript or adopted conversation id survives.
    @Published var workspaceEpoch = 0
    /// Bumped when a pushed page asks for the drawer. The drawer's state lives
    /// in RootView, and the destination modifier cannot reach it, so the request
    /// travels through the router instead of a second source of truth.
    @Published var drawerRequest = 0

    func requestDrawer() { drawerRequest += 1 }

    /// New chat = reset the workspace: the stack returns to the bare root and
    /// the root re-seeds. This is the ONE way a fresh conversation opens —
    /// never a pushed second page.
    func resetWorkspace() {
        path = []
        workspaceEpoch += 1
    }
}

/// Root shell — the conversation workspace IS the app; the drawer is quiet
/// chrome over it.
struct RootView: View {
    @StateObject private var router = Router()
    @ObservedObject private var quickActions = QuickActionBus.shared
    @State private var showDrawer = false
    /// The account sheet belongs to the shell, not the drawer: a route from a
    /// row must outlive the panel that opened it.
    @State private var showAccount = false

    // Task 85-e I9 — finger-tracked opening. `drawerEntryOffset` is the
    // panel's live offset while a leading-edge swipe pulls the drawer out
    // (negative = still mostly off-screen); a plain open resets it to 0 so
    // the standard .move transition runs. `edgeDragActive` keeps tracking
    // after the mount flips `showDrawer` true mid-gesture.
    @State private var drawerEntryOffset: CGFloat = 0
    @State private var edgeDragActive = false

    /// Finger travel (pt) that maps to a fully revealed drawer; over-pull
    /// rubber-bands. Same panel width/palette as ever — only the gesture
    /// machinery is new.
    private static let revealSpan: CGFloat = 280

    var body: some View {
        ZStack {
            NavigationStack(path: $router.path) {
                // THE WORKSPACE — the app's root surface. conversationID nil =
                // a fresh conversation; its empty state (greeting + composer
                // suggestions) lives inside this very screen. Keyed on
                // workspaceEpoch so a reset is a true re-seed.
                HomeDashboardView(
                    onNewChat: { router.path.append(.newChat) },
                    onOpenDrawer: {
                        drawerEntryOffset = 0
                        withAnimation(Aero.motion(Aero.spring)) { showDrawer = true }
                    },
                    onOpenChats: { router.path.append(.chats) },
                    onOpenAgent: { router.path.append(.explore) },
                    onOpenConversation: { id in router.path.append(.chat(id)) },
                    onStartPrompt: { prompt in router.path.append(.chatPrefill(prompt)) },
                    // The primary Voice entry opens local position sensing;
                    // dictation remains reachable from the Talk surface.
                    onOpenVoice: { router.path.append(.voicePosition) },
                    onOpenSettings: { router.path.append(.settings) }
                )
                .aeroDestinations()
            }
            .environmentObject(router)

            if showDrawer {
                AeroDrawer(
                    entryOffset: $drawerEntryOffset,
                    onRoute: { route in
                        withAnimation(Aero.motion(Aero.spring)) { showDrawer = false }
                        // "New chat" is a shell reset, never a pushed page:
                        // pushing chat(nil) over an adopted conversation would
                        // stack a second composer (the duplicate-composer
                        // hierarchy this shell exists to kill).
                        if case .chat(nil) = route {
                            router.resetWorkspace()
                        } else {
                            router.path.append(route)
                        }
                    },
                    onClose: { withAnimation(Aero.motion(Aero.spring)) { showDrawer = false } },
                    activeRoute: router.path.last,
                    onAccount: { withAnimation(Aero.motion(Aero.spring)) { showAccount = true } }
                )
                // The sheet's panel runs to the screen edge, and its own footer
                // keeps the 30 pt clearance the capture measures. Without this the
                // panel stops at the safe area and the device frame differs from
                // every render the gate approves.
                .transition(.opacity)
            }

            // The account menu, drawn as an in-app overlay. A native `.sheet`
            // here left every row tap inert on the simulator (the sheet stayed
            // open and the drawer behind it never closed), so the account menu
            // could not reach the inbox at all. The app already paints its own
            // drawer; this overlay is the same material and keeps the rows on
            // plain SwiftUI buttons.
            if showAccount {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.30)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(Aero.motion(Aero.spring)) { showAccount = false }
                        }
                        .accessibilityLabel("Close account menu")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction {
                            withAnimation(Aero.motion(Aero.spring)) { showAccount = false }
                        }
                    AccountSheetView(activeRoute: router.path.last) { route in
                        // Close the menu and the drawer, then route — in one
                        // transaction, no animation and no deferred hop. A
                        // deferred write is one more thing that can be lost;
                        // the destination is the point of the tap.
                        showAccount = false
                        showDrawer = false
                        if case .chat(nil) = route {
                            router.resetWorkspace()
                        } else {
                            router.path.append(route)
                        }
                    }
                    .frame(maxWidth: 540)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .zIndex(1)
            }
        }
        .simultaneousGesture(edgeOpenGesture)
        .onReceive(NotificationCenter.default.publisher(for: .gsOpenNotificationSettings)) { _ in
            withAnimation(Aero.motion(Aero.spring)) { showDrawer = false }
            router.path.append(.notificationsAlerts)
        }
        .onReceive(quickActions.$pendingRoute) { route in
            guard let route else { return }
            quickActions.consume()
            withAnimation(Aero.motion(Aero.spring)) { showDrawer = false }
            if case .chat(nil) = route {
                router.resetWorkspace()
            } else {
                router.path.append(route)
            }
        }
        // A pushed page cannot reach this state directly, so the request comes
        // through the router (NewChatView's header control).
        .onReceive(router.$drawerRequest.dropFirst()) { _ in
            drawerEntryOffset = 0
            withAnimation(Aero.motion(Aero.spring)) { showDrawer = true }
        }
        .tint(Aero.accent)
    }

    // MARK: Edge-swipe-to-open (Task 85-e I9)

    /// Panel rides the finger: fully off-screen until the swipe begins,
    /// at rest after `revealSpan` of travel, rubber-banded past that.
    private static func revealOffset(for raw: CGFloat) -> CGFloat {
        let travelled = raw - revealSpan
        return travelled < 0 ? travelled : travelled * 0.12
    }

    /// A rightward drag starting in the leading ~24pt strip opens the drawer
    /// with live tracking; a short or slow release springs it back shut.
    /// simultaneousGesture keeps the underlying controls fully interactive —
    /// the start-location gate is what confines it to the edge zone, and the
    /// Home-root gate keeps the edge single-purpose: once a screen is pushed,
    /// the leading edge belongs to the system's interactive-pop back swipe,
    /// never to both at once.
    private var edgeOpenGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard value.startLocation.x < 24, value.translation.width > 0 else { return }
                if !edgeDragActive {
                    // Leading-edge drawer reveal only from the Home root —
                    // pushed screens hand the edge to interactive pop.
                    guard router.path.isEmpty, !showDrawer else { return }
                    edgeDragActive = true
                    showDrawer = true   // mounts un-animated, straight at the finger
                }
                drawerEntryOffset = Self.revealOffset(for: value.translation.width)
            }
            .onEnded { value in
                guard edgeDragActive else { return }
                edgeDragActive = false
                let raw = value.translation.width
                let projected = value.predictedEndTranslation.width
                if raw > Self.revealSpan * 0.5 || projected > Self.revealSpan * 0.9 {
                    withAnimation(Aero.motion(Aero.spring)) { drawerEntryOffset = 0 }
                } else {
                    withAnimation(Aero.motion(Aero.spring)) { showDrawer = false }
                }
            }
    }
}

/// Install once per NavigationStack: resolves every pushed route.
struct AeroDestinations: ViewModifier {
    @EnvironmentObject private var router: Router
    func body(content: Content) -> some View {
        content.navigationDestination(for: AeroRoute.self) { route in
            switch route {
            case .chat(let id): ChatDetailView(conversationID: id)
            case .chatPrefill(let prompt): ChatDetailView(conversationID: nil, prefill: prompt)
            case .newChat: NewChatView(
                onStartChat: { prompt, autoSend in
                    router.path.append(autoSend ? .chatAutoSend(prompt) : .chatPrefill(prompt))
                },
                onAttach: { router.path.append(.chatAttach) },
                onOpenConversation: { router.path.append(.chat($0)) },
                onOpenAllChats: { router.path.append(.chats) },
                onOpenModels: { router.path.append(.modelCentre) },
                onOpenMenu: { router.requestDrawer() },
                onOpenExplore: { router.path.append(.explore) })
            case .modelPicker: ModelSelectionView(
                onBack: { router.path.removeLast() },
                onContinue: { router.path.removeLast() })
            // The Model Centre owns "Explore AI Models" — the picker above stays
            // routed for any other surface that wants the bare selection list.
            case .modelCentre: ModelCentreView()
            case .modelCompare: ModelCompareView()
            case .chatAutoSend(let prompt): ChatDetailView(conversationID: nil, prefill: prompt, autoSendPrefill: true)
            case .chatAttach: ChatDetailView(conversationID: nil, opensWithAttachments: true)
            case .settings: SettingsView(onRoute: { router.path.append($0) })
            case .settingsSection(let section):
                SettingsView(detail: section, onRoute: { router.path.append($0) })
            case .memory: MemoryManagementView()
            case .notifications: NotificationsView()
            case .notificationDetail(let id): NotificationDetailView(noticeID: id)
            case .helpArticle(let id): HelpArticleView(topicID: id)
            case .collection(let id): CollectionView(collectionID: id)
            case .tool(let id): ToolDetailView(toolID: id)
            case .responseStyle: ResponseStyleView()
            case .assistantAvatar: AssistantAvatarSettingsView()
            case .profilePersonalization: ProfilePersonalizationView()
            case .library: SavedLibraryView()
            case .libraryItem(let id): LibraryItemView(itemID: id)
            case .notificationsAlerts: NotificationsAlertsView()
            case .privacyDataControls: PrivacyDataControlsView()
            case .dataExportAccountDeletion: DataExportAccountDeletionView()
            case .accountSecurity: AccountSecurityView()
            case .subscriptionUsage: SubscriptionUsageView()
            case .helpSupport: HelpSupportView()
            case .connectedApps: ConnectedAppsView()
            case .voicePosition: VoicePositionView()
            case .voice: VoiceView()
            case .chatArchive: ArchivedChatsView()
            case .chatSearch: ChatSearchView()
            case .modelSelection: AiIntelligenceView()
            case .voiceSettings: VoiceSpeechView()
            case .speechEngine: SpeechEngineView()
            case .licences: LicencesView()
            case .travelAgent: TravelAgentView(onBack: { router.path.removeLast() }, onSendToChat: { prompt in router.path.append(.chatPrefill(prompt)) })
            case .explore: ExploreView(
                onOpenChat: { router.path.append($0) },
                onOpenDiscover: { router.path.append(.discover) },
                onOpenCollection: { router.path.append(.collection($0)) },
                onOpenTool: { router.path.append(.tool($0)) },
                onOpenTravelAgent: { router.path.append(.travelAgent) },
                // The dock's Home is a pop to the root surface; Settings is
                // the same push every other surface uses.
                onOpenHome: { router.path = [] },
                onOpenSettings: { router.path.append(.settings) }
            )
            case .discover: DiscoverView(
                onOpenChat: { router.path.append($0) },
                onOpenTravelAgent: { router.path.append(.travelAgent) },
                onOpenTool: { router.path.append(.tool($0)) },
                onBack: { router.path.removeLast() })

            // Section roots (drawer)
            case .chats: ChatsListView()
            case .profile: ProfilePreferencesView()
            case .billing: BillingView()
            }
        }
    }
}

extension View {
    func aeroDestinations() -> some View { modifier(AeroDestinations()) }
}
