import SwiftUI
import UIKit
import Combine

/// The settings contract — every switch, chip and slider on the Settings
/// screen is a real, remembered preference. State lives in @Published
/// properties (observable from any view) and writes through to UserDefaults
/// the moment it changes, so nothing forgets between launches. init()
/// hydrates from disk once, before any UI reads the store. Preference
/// persistence is local-first: switches whose subsystems arrive later (push,
/// passcode, memory) already remember their declared value — the same
/// client-held preference shape the benchmark apps use until their server
/// half is reachable.
@MainActor
final class SettingsStore: ObservableObject {

    static let shared = SettingsStore()

    private let defaults = UserDefaults.standard
    /// A one-shot mode for the in-flight new-chat route when Remember is off.
    /// It is consumed when ChatViewModel hydrates that route, never persisted as
    /// the next conversation's default.
    private var pendingNewChatMode: String?

    // Appearance
    @Published var theme: String { didSet { defaults.set(theme, forKey: K.theme) } }
    @Published var reduceAnimations: Bool { didSet { defaults.set(reduceAnimations, forKey: K.reduceAnimations); propagateFlags() } }
    // Chat
    @Published var enterToSend: Bool { didSet { defaults.set(enterToSend, forKey: K.enterToSend) } }
    @Published var autoTitle: Bool { didSet { defaults.set(autoTitle, forKey: K.autoTitle) } }
    /// The bot identity shown beside every assistant reply; IDs match Android.
    @Published var assistantAvatar: String { didSet { defaults.set(assistantAvatar, forKey: K.assistantAvatar) } }
    // AI
    @Published var memory: Bool { didSet { defaults.set(memory, forKey: K.memory) } }

    /// Commit 1(b): answer from the on-device engine before the network.
    ///
    /// Default OFF, deliberately, and for the same reason as on Android: local is
    /// not uniformly faster, it burns battery, and a default that silently moves
    /// a user's chat data from a server to the device is a decision the user has
    /// to make. With it off, `ChatViewModel` takes exactly the path it took
    /// before this existed.
    @Published var preferLocal: Bool { didSet { defaults.set(preferLocal, forKey: K.preferLocal) } }
    @Published var reasoning: String { didSet { defaults.set(reasoning, forKey: K.reasoning) } }

    // Model Selection & Reasoning Effort — docs/reference/pending/
    // model-selection.png. Keys and defaults mirror Android's SettingsStore
    // (`settings.preferredModel`, `.reasoningEffort`, `.rememberChoices`), so
    // a cross-platform export carries one vocabulary.
    @Published var preferredModel: String { didSet { defaults.set(preferredModel, forKey: K.preferredModel) } }
    @Published var reasoningEffort: String { didSet { defaults.set(reasoningEffort, forKey: K.reasoningEffort) } }
    @Published var rememberChoices: Bool {
        didSet {
            defaults.set(rememberChoices, forKey: K.rememberChoices)
            if rememberChoices {
                defaults.set(
                    ModelRouter.modeForMessage(effort: reasoningEffort, autoSelect: autoSelectModel),
                    forKey: "gs.mode.new")
            } else {
                defaults.removeObject(forKey: "gs.mode.new")
                pendingNewChatMode = nil
            }
        }
    }
    /// Automatic reasoning starts ON. The send path sends `auto` so the GS
    /// server can route from the real message and its attachments; when OFF,
    /// the reader's explicit effort maps to the wire mode. Client-side keyword
    /// guesses never masquerade as provider selection.
    @Published var autoSelectModel: Bool {
        didSet {
            defaults.set(autoSelectModel, forKey: K.autoSelectModel)
            if rememberChoices {
                defaults.set(
                    ModelRouter.modeForMessage(effort: reasoningEffort, autoSelect: autoSelectModel),
                    forKey: "gs.mode.new")
            }
        }
    }

    // Data Export & Account Deletion — the retention controls are read by
    // DataRetention.purgeExpired, the only consumer. Auto-delete defaults OFF
    // even though the mock draws it on: deleting old chats on first launch is
    // not a safe default. The switch shows the stored value.
    @Published var dataRetentionMonths: Int { didSet { defaults.set(dataRetentionMonths, forKey: K.dataRetentionMonths) } }
    @Published var autoDeleteInactive: Bool { didSet { defaults.set(autoDeleteInactive, forKey: K.autoDeleteInactive) } }
    // Security
    @Published var biometricUnlock: Bool { didSet { defaults.set(biometricUnlock, forKey: K.biometricUnlock) } }
    /// Epoch millis of the last successful biometric check; 0 when none.
    @Published var lastSecurityCheckMillis: Double { didSet { defaults.set(lastSecurityCheckMillis, forKey: K.lastSecurityCheck) } }
    // Notifications
    @Published var pushNotifications: Bool { didSet { defaults.set(pushNotifications, forKey: K.pushNotifications) } }
    // Notification kinds + quiet hours — the Notifications & Alerts sheet.
    // Persisted now, read by the notice path when it lands; same precedent as
    // the push switch above. Keys mirror Android's so a cross-platform export
    // carries one vocabulary.
    @Published var noticeMessages: Bool { didSet { defaults.set(noticeMessages, forKey: K.noticeMessages) } }
    @Published var noticeAiUpdates: Bool { didSet { defaults.set(noticeAiUpdates, forKey: K.noticeAiUpdates) } }
    @Published var noticeTips: Bool { didSet { defaults.set(noticeTips, forKey: K.noticeTips) } }
    @Published var noticeAccountActivity: Bool { didSet { defaults.set(noticeAccountActivity, forKey: K.noticeAccountActivity) } }
    @Published var noticeProductUpdates: Bool { didSet { defaults.set(noticeProductUpdates, forKey: K.noticeProductUpdates) } }
    @Published var noticeInApp: Bool { didSet { defaults.set(noticeInApp, forKey: K.noticeInApp) } }
    @Published var noticeDnd: Bool { didSet { defaults.set(noticeDnd, forKey: K.noticeDnd) } }
    @Published var quietHoursEnabled: Bool { didSet { defaults.set(quietHoursEnabled, forKey: K.quietHoursEnabled) } }
    @Published var quietStartMinute: Int { didSet { defaults.set(quietStartMinute, forKey: K.quietStartMinute) } }
    @Published var quietEndMinute: Int { didSet { defaults.set(quietEndMinute, forKey: K.quietEndMinute) } }

    /// The per-kind gate the notice path reads — the twin of Android's
    /// `SettingsStore.noticeEnabled`. An id with no row must not default to on.
    func noticeEnabled(_ kindId: String) -> Bool {
        switch kindId {
        case "messages": return noticeMessages
        case "ai-updates": return noticeAiUpdates
        case "tips": return noticeTips
        case "account-activity": return noticeAccountActivity
        case "product-updates": return noticeProductUpdates
        default: return false
        }
    }

    // MARK: - Model selection

    /// Effort tile -> wire mode. The wire accepts exactly
    /// `flash | thinking | auto`, so Minimal and Light are the same mode today:
    /// the tile remembers which one was tapped, the server cannot yet tell them
    /// apart. Widening this is a backend change, not a UI one.
    static func wireMode(forEffort effort: String) -> String {
        ModelRouter.mode(for: effort)
    }

    /// Stage the mode for the route that is about to open. With Remember on,
    /// it is also the persisted default for subsequent new conversations; with
    /// Remember off, it exists only until the new ChatViewModel reads it.
    func stageNewChatMode(_ mode: String) {
        guard ["flash", "thinking", "auto"].contains(mode) else { return }
        if rememberChoices {
            pendingNewChatMode = nil
            defaults.set(mode, forKey: "gs.mode.new")
        } else {
            defaults.removeObject(forKey: "gs.mode.new")
            pendingNewChatMode = mode
        }
    }

    /// Read-and-clear the one-shot mode for a route when Remember is off.
    func takePendingNewChatMode() -> String? {
        defer { pendingNewChatMode = nil }
        return pendingNewChatMode
    }

    /// Writes the tile and, when Remember is enabled, updates the default mode
    /// for a brand-new chat. Automatic reasoning is resolved at send time from
    /// the current setting; the GS server remains the provider-model router.
    func applyReasoningEffort(_ effort: String, fromTile: Bool = true) {
        reasoningEffort = effort
        // An explicit effort tap must affect the next reply. Automatic
        // reasoning remains opt-in via its own switch; model-card selection
        // and reset are not explicit effort taps.
        if fromTile && autoSelectModel { autoSelectModel = false }
        if rememberChoices {
            defaults.set(
                ModelRouter.modeForMessage(effort: effort, autoSelect: autoSelectModel),
                forKey: "gs.mode.new")
        } else {
            defaults.removeObject(forKey: "gs.mode.new")
        }
    }

    /// Picking a model also moves the effort chip to that model's default, so
    /// the tap is visible immediately instead of storing a label nothing acts
    /// on — the same rule Android's `updatePreferredModel` implements.
    func applyPreferredModel(_ id: String) {
        let model = GsModel.byId(id)
        preferredModel = model.rawValue
        applyReasoningEffort(model.defaultEffort, fromTile: false)
    }

    /// Back to the mock's recommended pair: Pro, Standard effort, remembering.
    func resetModelPreferences() {
        preferredModel = "pro"
        rememberChoices = true
        autoSelectModel = true
        applyReasoningEffort("standard", fromTile: false)
    }

    // Accessibility
    @Published var fontScale: Double { didSet { defaults.set(fontScale, forKey: K.fontScale); propagateFlags() } }
    @Published var highContrast: Bool { didSet { defaults.set(highContrast, forKey: K.highContrast); propagateFlags() } }
    @Published var reduceMotion: Bool { didSet { defaults.set(reduceMotion, forKey: K.reduceMotion); propagateFlags() } }
    @Published var screenReaderHints: Bool { didSet { defaults.set(screenReaderHints, forKey: K.screenReaderHints); propagateFlags() } }
    @Published var haptics: Bool { didSet { defaults.set(haptics, forKey: K.haptics) } }

    /// Pushes the accessibility values into the plain flag store that
    /// dynamic colour providers and Aero fonts/motion read (they cannot
    /// observe ObservableObjects from non-isolated closures).
    private func propagateFlags() {
        let flags = GSAccessibilityFlags.shared
        flags.highContrast = highContrast
        flags.reduceMotion = reduceMotion
        flags.reduceAnimations = reduceAnimations
        flags.screenReaderHints = screenReaderHints
        flags.fontScale = CGFloat(fontScale)
    }

    private init() {
        theme = defaults.string(forKey: K.theme) ?? "System"
        reduceAnimations = defaults.object(forKey: K.reduceAnimations) as? Bool ?? false
        enterToSend = defaults.object(forKey: K.enterToSend) as? Bool ?? true
        autoTitle = defaults.object(forKey: K.autoTitle) as? Bool ?? true
        assistantAvatar = AssistantAvatarStyle.fromStoredValue(
            defaults.string(forKey: K.assistantAvatar)
        ).rawValue
        memory = defaults.object(forKey: K.memory) as? Bool ?? true
        // false, not true. An absent key must mean OFF.
        preferLocal = defaults.object(forKey: K.preferLocal) as? Bool ?? false
        reasoning = defaults.string(forKey: K.reasoning) ?? "Medium"
        preferredModel = defaults.string(forKey: K.preferredModel) ?? "pro"
        reasoningEffort = defaults.string(forKey: K.reasoningEffort) ?? "standard"
        autoSelectModel = defaults.object(forKey: K.autoSelectModel) as? Bool ?? true
        // true, like Android: the tile the reader taps and the default the next
        // new chat picks are the same choice until they say otherwise.
        rememberChoices = defaults.object(forKey: K.rememberChoices) as? Bool ?? true
        dataRetentionMonths = defaults.object(forKey: K.dataRetentionMonths) as? Int ?? 12
        autoDeleteInactive = defaults.object(forKey: K.autoDeleteInactive) as? Bool ?? false
        // false, not true: a lock is opt-in. Android's store has always
        // defaulted off, and an app that arms a biometric prompt before the
        // user asked for one is a lock they never chose.
        biometricUnlock = defaults.object(forKey: K.biometricUnlock) as? Bool ?? false
        lastSecurityCheckMillis = defaults.double(forKey: K.lastSecurityCheck)
        pushNotifications = defaults.object(forKey: K.pushNotifications) as? Bool ?? true
        noticeMessages = defaults.object(forKey: K.noticeMessages) as? Bool ?? true
        noticeAiUpdates = defaults.object(forKey: K.noticeAiUpdates) as? Bool ?? true
        noticeTips = defaults.object(forKey: K.noticeTips) as? Bool ?? true
        noticeAccountActivity = defaults.object(forKey: K.noticeAccountActivity) as? Bool ?? true
        noticeProductUpdates = defaults.object(forKey: K.noticeProductUpdates) as? Bool ?? true
        noticeInApp = defaults.object(forKey: K.noticeInApp) as? Bool ?? true
        noticeDnd = defaults.object(forKey: K.noticeDnd) as? Bool ?? false
        quietHoursEnabled = defaults.object(forKey: K.quietHoursEnabled) as? Bool ?? false
        quietStartMinute = defaults.object(forKey: K.quietStartMinute) as? Int ?? 22 * 60
        quietEndMinute = defaults.object(forKey: K.quietEndMinute) as? Int ?? 7 * 60
        fontScale = defaults.object(forKey: K.fontScale) as? Double ?? 1.0
        highContrast = defaults.object(forKey: K.highContrast) as? Bool ?? false
        reduceMotion = defaults.object(forKey: K.reduceMotion) as? Bool ?? false
        screenReaderHints = defaults.object(forKey: K.screenReaderHints) as? Bool ?? false
        haptics = defaults.object(forKey: K.haptics) as? Bool ?? true
        if rememberChoices {
            let savedMode = defaults.string(forKey: "gs.mode.new")
            if !["flash", "thinking", "auto"].contains(savedMode ?? "") {
                defaults.set(
                    ModelRouter.modeForMessage(effort: reasoningEffort, autoSelect: autoSelectModel),
                    forKey: "gs.mode.new")
            }
        } else {
            defaults.removeObject(forKey: "gs.mode.new")
        }
        propagateFlags()
    }

    /// Shared motion gate (Task 85-e): the in-app Reduce animations / Reduce
    /// motion toggles OR the system Reduce Motion accessibility setting.
    /// KineticPressStyle and the aurora/skeleton loops read this and hold
    /// still (scale 1.0, no spring, static frames) when any of them is set.
    /// UIAccessibility.isReduceMotionEnabled is documented safe to read from
    /// any thread; the store itself is @MainActor and every reader here is
    /// main-thread UI code.
    var animationReduced: Bool {
        reduceAnimations || reduceMotion || UIAccessibility.isReduceMotionEnabled
    }

    private enum K {
        static let theme = "settings.theme"
        static let reduceAnimations = "settings.reduceAnimations"
        static let enterToSend = "settings.enterToSend"
        static let autoTitle = "settings.autoTitle"
        static let assistantAvatar = "settings.assistantAvatar"
        static let memory = "settings.memory"
        static let preferLocal = "settings.preferLocal"
        static let reasoning = "settings.reasoning"
        static let preferredModel = "settings.preferredModel"
        static let reasoningEffort = "settings.reasoningEffort"
        static let rememberChoices = "settings.rememberChoices"
        static let autoSelectModel = "settings.autoSelectModel"
        static let dataRetentionMonths = "settings.retention.months"
        static let autoDeleteInactive = "settings.retention.autoDelete"
        static let biometricUnlock = "settings.biometricUnlock"
        static let lastSecurityCheck = "settings.lastSecurityCheck"
        static let pushNotifications = "settings.pushNotifications"
        static let noticeMessages = "settings.notice.messages"
        static let noticeAiUpdates = "settings.notice.aiUpdates"
        static let noticeTips = "settings.notice.tips"
        static let noticeAccountActivity = "settings.notice.accountActivity"
        static let noticeProductUpdates = "settings.notice.productUpdates"
        static let noticeInApp = "settings.notice.inApp"
        static let noticeDnd = "settings.notice.dnd"
        static let quietHoursEnabled = "settings.quietHours.enabled"
        static let quietStartMinute = "settings.quietHours.start"
        static let quietEndMinute = "settings.quietHours.end"
        static let fontScale = "settings.fontScale"
        static let highContrast = "settings.highContrast"
        static let reduceMotion = "settings.reduceMotion"
        static let screenReaderHints = "settings.screenReaderHints"
        static let haptics = "settings.haptics"
    }
}
