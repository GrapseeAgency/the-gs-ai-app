package com.grapsee.gsai.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * The settings contract — every switch, chip and slider on the Settings
 * screen is a real, remembered preference. State lives in snapshot objects
 * (observable from any composable, readable anywhere) and writes through to
 * SharedPreferences the moment it changes, so nothing forgets between
 * launches. init() hydrates from disk once, from GSApplication, before any
 * UI reads the store.
 *
 * HONESTY CONTRACT: a row exists here only if some runtime code path reads
 * it. The 0.77.7 sweep deleted nine fields (auto-title, double-tap send,
 * memory, personalisation, reasoning effort, training opt-in, passcode,
 * biometric unlock, AI language) whose toggles persisted but were read by
 * nothing — a switch that does nothing is worse than no switch. Remaining
 * keys are live; prefer-local and push-notifications have real consumers.
 */
object SettingsStore {
    private const val PREFS = "gs_settings"
    private var prefs: SharedPreferences? = null
    /** One-shot mode held only in memory when a new chat must not remember it. */
    private var pendingNewChatMode: String? = null

    // Appearance
    var themeMode by mutableStateOf("System"); private set
    /** One of the six families in `GsAccents` — a real re-theme, not a swatch. */
    var accentId by mutableStateOf("apricot"); private set
    /** Blurred | Gradient | Solid — how much of the bloom backdrop is drawn. */
    var backgroundStyle by mutableStateOf("Blurred"); private set
    var reduceAnimations by mutableStateOf(false); private set
    // AI
    /**
     * Commit 1(b) of the mobile wiring: prefer the on-device engine over the
     * provider when a model is installed.
     *
     * DEFAULT OFF, deliberately. The local path is only faster than a provider
     * round trip on some prompts and some devices, it burns battery, and a
     * default that silently changes where a user's chat data goes is a decision
     * the user has to make. The device-class check runs before the network call
     * ONLY while this is true; with it off, routing is exactly as it was.
     */
    var preferLocal by mutableStateOf(false); private set
    // Notifications
    /**
     * The master switch on Notifications & Alerts. It keeps the key the app has
     * always used (`settings.pushNotifications`) so no existing writer orients
     * around an orphan; what changed is that [com.grapsee.gsai.data.notifications.GsNotifier]
     * now consults it on the way to every `notify()`. Until then the switch
     * persisted and nothing read it, which is the exact failure this file's
     * HONESTY CONTRACT exists to catch.
     */
    var pushNotifications by mutableStateOf(true); private set
    /** Per-type switches — the mock's five "Notification Types" rows. Each one
     *  is read by GsNotifier.allows() before a notice of that kind posts. */
    var noticeMessages by mutableStateOf(true); private set
    var noticeAiUpdates by mutableStateOf(true); private set
    var noticeTips by mutableStateOf(true); private set
    var noticeAccountActivity by mutableStateOf(true); private set
    var noticeProductUpdates by mutableStateOf(true); private set
    /** The "In-App Notifications" channel row. Read by the in-app notice
     *  surfaces (the LiveUpdate card on Your chats) to decide whether to show
     *  themselves, so it is a live switch rather than a second master. */
    var noticeInApp by mutableStateOf(true); private set
    /** Quiet Hours: the window itself is remembered, and GsNotifier suppresses
     *  live posts inside it. Off by default — a switch that hushes the phone
     *  without being asked is the wrong default. */
    var quietHoursEnabled by mutableStateOf(false); private set
    var quietStartMinute by mutableStateOf(22 * 60); private set
    var quietEndMinute by mutableStateOf(7 * 60); private set
    /** Biometric Login. Read by the app-lock gate in GsNavHost, which refuses
     *  to show the shell until BiometricPrompt succeeds — a lock that nothing
     *  checks would be the dead switch this file's contract forbids. */
    var biometricUnlock by mutableStateOf(false); private set
    /** When the last successful biometric check happened, epoch millis; 0 when
     *  there has never been one. The Account & Security closing card reports
     *  this instead of an invented "Today, 9:12 AM". */
    var lastSecurityCheckMillis by mutableStateOf(0L); private set
    /** Memory: whether Nexly keeps and surfaces saved memories. iOS twin:
     *  SettingsStore.memory. The Memory Management mock's "Memory is ON" pill
     *  reads and writes this; default ON because the app already remembers. */
    var memory by mutableStateOf(true); private set
    /** The assistant's four-way bot-avatar selection, used by every reply. */
    var assistantAvatar by mutableStateOf(AssistantAvatarStyle.CLOVER); private set
    // Accessibility
    var fontScale by mutableStateOf(1.0f); private set
    var highContrast by mutableStateOf(false); private set
    var reduceMotion by mutableStateOf(false); private set
    var screenReaderHints by mutableStateOf(false); private set
    var haptics by mutableStateOf(true); private set

    // ---- Read-aloud delivery (Settings → Voice → Speech engine) ----
    /**
     * How fast read-aloud speaks, and at what pitch.
     *
     * These live here rather than in the Speech engine screen's own `remember`
     * because [TtsFocus] reads them on every utterance: a slider whose value
     * dies with the page is the dead-control failure this settings tree keeps
     * removing. The screen offers three steps each; anything else a restored
     * backup puts here is clamped by the engine itself.
     */
    var ttsRate by mutableStateOf(1.0f); private set
    var ttsPitch by mutableStateOf(1.0f); private set

    // ---- Model selection (docs/reference/pending/model-selection.png) ----
    /** The model radio the reference draws. Persisted because the screen used
     *  to hold this in a local `remember`, so the tick jumped back to Pro on
     *  every visit. NOTE: the backend ignores a client-chosen model
     *  (`src/app/api/v1/conversations/[id]/route.ts:20`), so this is a stored
     *  preference, not routing. The screen says so in one footnote. */
    var preferredModel by mutableStateOf("pro"); private set
    /** The effort tile. Kept separate from [chatMode] on purpose: the wire only
     *  has three modes, so Minimal and Light would both read `flash` and two
     *  tiles would light up at once. */
    var reasoningEffort by mutableStateOf("standard"); private set
    /** "Remember my choices" — decides whether a new chat keeps the last mode. */
    var rememberChoices by mutableStateOf(true); private set
    /** Automatic reasoning starts ON. The send path sends `auto` so the GS
     *  server can route from the real message/attachments; when OFF, the user's
     *  explicit effort maps to the wire mode. Client keyword guesses never
     *  masquerade as provider selection. */
    var autoSelectModel by mutableStateOf(true); private set

    // ---- Data Export & Account Deletion ----
    /** How many months of untouched conversations are kept when auto-delete is
     *  on. Read by [DataRetention.purgeExpired], which is the only consumer. */
    var dataRetentionMonths by mutableStateOf(12); private set
    /** Auto-delete of inactive conversations. OFF by default: deleting a
     *  reader's old chats on first launch is not a safe default, even though
     *  the reference draws the switch on. The switch shows the stored value. */
    var autoDeleteInactive by mutableStateOf(false); private set

    /**
     * The real log behind Privacy → Search History: every query actually
     * submitted from Chat History & Search, newest first, capped at 50.
     *
     * This is what turns that row from a statement into a destination — the
     * screen lists these entries, deletes one, or clears the lot. Nothing
     * leaves the device; the log is local because the search itself is.
     */
    var searchHistory by mutableStateOf<List<SearchEntry>>(emptyList()); private set

    data class SearchEntry(val query: String, val atMillis: Long)

    /** Call once from GSApplication before any UI reads the store. */
    fun init(context: Context) {
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val p = prefs ?: return
        // Per-key guards: a preference written by an older build under a
        // different type (or an OEM backup restore mangling one value) must
        // cost that ONE key its default — never the whole launch. A bare
        // getBoolean here throws ClassCastException inside Application
        // onCreate, which reads on the device as "app opens, instantly
        // closes, every single time".
        themeMode = p.string(K.themeMode, themeMode)
        accentId = p.string(K.accentId, accentId)
        backgroundStyle = p.string(K.backgroundStyle, backgroundStyle)
        reduceAnimations = p.bool(K.reduceAnimations, reduceAnimations)
        // false is the field's own value, so an unset key means OFF. Turning
        // local AI on without asking is the worse failure.
        preferLocal = p.bool(K.preferLocal, preferLocal)
        pushNotifications = p.bool(K.pushNotifications, pushNotifications)
        noticeMessages = p.bool(K.noticeMessages, noticeMessages)
        noticeAiUpdates = p.bool(K.noticeAiUpdates, noticeAiUpdates)
        noticeTips = p.bool(K.noticeTips, noticeTips)
        noticeAccountActivity = p.bool(K.noticeAccountActivity, noticeAccountActivity)
        noticeProductUpdates = p.bool(K.noticeProductUpdates, noticeProductUpdates)
        noticeInApp = p.bool(K.noticeInApp, noticeInApp)
        quietHoursEnabled = p.bool(K.quietHoursEnabled, quietHoursEnabled)
        quietStartMinute = p.integer(K.quietStartMinute, quietStartMinute)
        quietEndMinute = p.integer(K.quietEndMinute, quietEndMinute)
        biometricUnlock = p.bool(K.biometricUnlock, biometricUnlock)
        lastSecurityCheckMillis = p.long(K.lastSecurityCheckMillis, lastSecurityCheckMillis)
        memory = p.bool(K.memory, memory)
        assistantAvatar = AssistantAvatarStyle.fromId(p.string(K.assistantAvatar, assistantAvatar.id))
        fontScale = validFontScale(p.flt(K.fontScale, fontScale))
        highContrast = p.bool(K.highContrast, highContrast)
        reduceMotion = p.bool(K.reduceMotion, reduceMotion)
        screenReaderHints = p.bool(K.screenReaderHints, screenReaderHints)
        haptics = p.bool(K.haptics, haptics)
        ttsRate = p.flt(K.ttsRate, ttsRate)
        ttsPitch = p.flt(K.ttsPitch, ttsPitch)
        preferredModel = p.string(K.preferredModel, preferredModel)
        reasoningEffort = p.string(K.reasoningEffort, reasoningEffort)
        rememberChoices = p.bool(K.rememberChoices, rememberChoices)
        autoSelectModel = p.bool(K.autoSelectModel, autoSelectModel)
        if (!rememberChoices) {
            p.edit().remove("mode.new").apply()
        } else {
            val saved = p.getString("mode.new", null)
            if (saved !in setOf("flash", "thinking", "auto")) {
                p.edit().putString(
                    "mode.new",
                    ModelRouter.modeForMessage(reasoningEffort, autoSelectModel),
                ).apply()
            }
        }
        dataRetentionMonths = p.integer(K.dataRetentionMonths, dataRetentionMonths)
        autoDeleteInactive = p.bool(K.autoDeleteInactive, autoDeleteInactive)
        searchHistory = decodeSearchHistory(p.string(K.searchHistory, ""))
    }

    private fun SharedPreferences.bool(key: String, fallback: Boolean): Boolean =
        runCatching { getBoolean(key, fallback) }.getOrDefault(fallback)

    private fun SharedPreferences.string(key: String, fallback: String): String =
        runCatching { getString(key, null) ?: fallback }.getOrDefault(fallback)

    private fun SharedPreferences.flt(key: String, fallback: Float): Float =
        runCatching { getFloat(key, fallback) }.getOrDefault(fallback)

    private fun SharedPreferences.integer(key: String, fallback: Int): Int =
        runCatching { getInt(key, fallback) }.getOrDefault(fallback)

    private fun SharedPreferences.long(key: String, fallback: Long): Long =
        runCatching { getLong(key, fallback) }.getOrDefault(fallback)

    private object K {
        const val themeMode = "settings.themeMode"
        const val accentId = "settings.accentId"
        const val backgroundStyle = "settings.backgroundStyle"
        const val reduceAnimations = "settings.reduceAnimations"
        const val preferLocal = "settings.preferLocal"
        const val pushNotifications = "settings.pushNotifications"
        const val noticeMessages = "settings.notice.messages"
        const val noticeAiUpdates = "settings.notice.aiUpdates"
        const val noticeTips = "settings.notice.tips"
        const val noticeAccountActivity = "settings.notice.accountActivity"
        const val noticeProductUpdates = "settings.notice.productUpdates"
        const val noticeInApp = "settings.notice.inApp"
        const val quietHoursEnabled = "settings.quietHours.enabled"
        const val quietStartMinute = "settings.quietHours.start"
        const val quietEndMinute = "settings.quietHours.end"
        const val biometricUnlock = "settings.biometricUnlock"
        const val lastSecurityCheckMillis = "settings.lastSecurityCheck"
        const val memory = "settings.memory"
        const val assistantAvatar = "settings.assistantAvatar"
        const val fontScale = "settings.fontScale"
        const val highContrast = "settings.highContrast"
        const val reduceMotion = "settings.reduceMotion"
        const val screenReaderHints = "settings.screenReaderHints"
        const val haptics = "settings.haptics"
        const val ttsRate = "settings.tts.rate"
        const val ttsPitch = "settings.tts.pitch"
        const val preferredModel = "settings.preferredModel"
        const val reasoningEffort = "settings.reasoningEffort"
        const val rememberChoices = "settings.rememberChoices"
        const val autoSelectModel = "settings.autoSelectModel"
        const val dataRetentionMonths = "settings.retention.months"
        const val autoDeleteInactive = "settings.retention.autoDelete"
        const val searchHistory = "settings.searchHistory"
    }

    private fun put(key: String, value: Boolean) {
        prefs?.edit()?.putBoolean(key, value)?.apply()
    }

    private fun put(key: String, value: String) {
        prefs?.edit()?.putString(key, value)?.apply()
    }

    private fun put(key: String, value: Float) {
        prefs?.edit()?.putFloat(key, value)?.apply()
    }

    private fun put(key: String, value: Int) {
        prefs?.edit()?.putInt(key, value)?.apply()
    }

    private fun put(key: String, value: Long) {
        prefs?.edit()?.putLong(key, value)?.apply()
    }

    /**
     * FLASH MODE (Phase 3) — the composer's thinking mode, persisted PER
     * CONVERSATION (key `mode.<conversationId>`; a brand-new chat falls back
     * to `mode.new` so the choice survives until the conversation exists).
     * Only the three wire values are honored; an invalid or missing value
     * falls back to the currently selected reasoning controls. Remember
     * controls the new-chat default, not whether the current chat can use a
     * selected mode.
     */
    fun chatMode(conversationId: String?): String {
        // Use the selected controls for the current chat. Remember controls
        // whether this mode becomes the persisted new-chat default, not whether
        // the current request can honor the choice.
        val defaultMode = ModelRouter.modeForMessage(reasoningEffort, autoSelectModel)
        val valid = setOf("flash", "thinking", "auto")
        if (conversationId == null) {
            pendingNewChatMode?.takeIf { it in valid }?.let { pending ->
                pendingNewChatMode = null
                return pending
            }
        }
        val p = prefs
        if (conversationId != null) {
            val perChat = p?.getString("mode.$conversationId", null)
            if (perChat != null && perChat in valid) return perChat
            pendingNewChatMode?.takeIf { it in valid }?.let { pending ->
                pendingNewChatMode = null
                put("mode.$conversationId", pending)
                return pending
            }
        }
        if (!rememberChoices) return defaultMode
        return p?.getString("mode.new", null)?.takeIf { it in valid } ?: defaultMode
    }

    fun setChatMode(conversationId: String?, mode: String) {
        if (mode !in setOf("flash", "thinking", "auto")) return
        if (conversationId == null) {
            // Keep the current new-chat choice available to this screen even
            // when it must not become the default for future conversations.
            pendingNewChatMode = mode
            if (rememberChoices) put("mode.new", mode)
            else prefs?.edit()?.remove("mode.new")?.apply()
            return
        }
        // A per-conversation choice belongs to that conversation and is never
        // suppressed by Remember my choices.
        put("mode.$conversationId", mode)
        pendingNewChatMode = null
    }

    // ---- Model selection -------------------------------------------------
    /** Effort tile -> wire mode.
     *
     *  The wire accepts exactly `flash | thinking | auto`
     *  (`src/lib/model-capabilities.ts:515-521`), so **Minimal and Light are the
     *  same mode today**: the tile remembers which one was tapped, the server
     *  cannot yet tell them apart. Widening this is a backend change, not a UI
     *  one.
     *
     *  The timings printed on the tiles ("~ 1–2 seconds" … "~ 10–30 seconds")
     *  are the owner's copy from the reference art, NOT measurements of this
     *  build. They are a label on the choice, not a promise. */
    fun wireModeForEffort(effort: String): String = ModelRouter.modeFor(effort)

    /** Inverse of [wireModeForEffort], used when a stored mode is all we have.
     *  `flash` maps to `light` because that is the tier's own name; `minimal`
     *  can only come back from the tile the user tapped. */
    fun effortForMode(mode: String): String = when (mode) {
        "thinking" -> "high"
        "auto" -> "standard"
        else -> "light"
    }

    /**
     * Stores the model. When the id is one of the picker's four
     * ([GsModel]), the effort chip also moves to that model's default, so the
     * tap is visible immediately instead of storing a label nothing acts on.
     *
     * An id the picker does not define is stored verbatim: the Settings AI page
     * has its own four-model vocabulary, and coercing it to `pro` silently
     * discarded that page's choice.
     */
    fun updatePreferredModel(v: String) {
        val model = GsModel.entries.firstOrNull { it.id == v }
        preferredModel = v
        put(K.preferredModel, v)
        // Not a tile tap: picking a model must not silently switch Automatic
        // reasoning off, it only moves the effort chip to that model's default.
        if (model != null) updateReasoningEffort(model.defaultEffort, fromTile = false)
    }

    /**
     * Writes the tile AND the wire mode, so "the chip I tapped" and "what the
     * next reply does" never disagree.
     *
     * A tap on an effort tile is an explicit instruction, so it also turns
     * Automatic reasoning OFF: with it ON the send path would use `auto` and
     * the tap would leave no trace — four tiles that do nothing visible. The
     * switch stays available for the reader who wants the server to decide;
     * picking a model ([updatePreferredModel]) is not a tile tap and leaves it
     * alone.
     */
    fun updateReasoningEffort(v: String, fromTile: Boolean = true) {
        reasoningEffort = v
        put(K.reasoningEffort, v)
        if (fromTile && autoSelectModel) {
            autoSelectModel = false
            put(K.autoSelectModel, false)
        }
        if (rememberChoices) {
            put("mode.new", ModelRouter.modeForMessage(v, autoSelectModel))
        } else {
            prefs?.edit()?.remove("mode.new")?.apply()
        }
    }

    fun updateRememberChoices(v: Boolean) {
        rememberChoices = v
        put(K.rememberChoices, v)
        pendingNewChatMode = null
        if (v) put("mode.new", ModelRouter.modeForMessage(reasoningEffort, autoSelectModel))
        else prefs?.edit()?.remove("mode.new")?.apply()
    }

    fun updateAutoSelectModel(v: Boolean) {
        autoSelectModel = v
        put(K.autoSelectModel, v)
        if (rememberChoices) put("mode.new", ModelRouter.modeForMessage(reasoningEffort, v))
    }

    // ---- Data retention --------------------------------------------------
    fun updateDataRetentionMonths(v: Int) {
        dataRetentionMonths = v.coerceIn(1, 24)
        put(K.dataRetentionMonths, dataRetentionMonths)
    }

    fun updateAutoDeleteInactive(v: Boolean) {
        autoDeleteInactive = v
        put(K.autoDeleteInactive, v)
    }

    // Appearance
    fun updateThemeMode(v: String) { themeMode = v; put(K.themeMode, v) }
    fun updateAccentId(v: String) { accentId = v; put(K.accentId, v) }
    fun updateBackgroundStyle(v: String) { backgroundStyle = v; put(K.backgroundStyle, v) }
    fun updateReduceAnimations(v: Boolean) { reduceAnimations = v; put(K.reduceAnimations, v) }

    /** Commit 1(b). See the field for why the default is off. */
    fun updatePreferLocal(v: Boolean) { preferLocal = v; put(K.preferLocal, v) }
    // Notifications
    fun updatePushNotifications(v: Boolean) { pushNotifications = v; put(K.pushNotifications, v) }

    /** Which per-type switch belongs to a `GsNotifier.Kind` id. The mapping
     *  lives here rather than on the enum so the store keeps no dependency on
     *  the notifications package. */
    fun noticeEnabled(kindId: String): Boolean = when (kindId) {
        "messages" -> noticeMessages
        "ai-updates" -> noticeAiUpdates
        "tips" -> noticeTips
        "account-activity" -> noticeAccountActivity
        "product-updates" -> noticeProductUpdates
        // An id with no row must not silently default to on.
        else -> false
    }

    fun updateNoticeEnabled(kindId: String, v: Boolean) {
        when (kindId) {
            "messages" -> { noticeMessages = v; put(K.noticeMessages, v) }
            "ai-updates" -> { noticeAiUpdates = v; put(K.noticeAiUpdates, v) }
            "tips" -> { noticeTips = v; put(K.noticeTips, v) }
            "account-activity" -> { noticeAccountActivity = v; put(K.noticeAccountActivity, v) }
            "product-updates" -> { noticeProductUpdates = v; put(K.noticeProductUpdates, v) }
        }
    }

    fun updateNoticeInApp(v: Boolean) { noticeInApp = v; put(K.noticeInApp, v) }

    fun updateQuietHoursEnabled(v: Boolean) {
        quietHoursEnabled = v; put(K.quietHoursEnabled, v)
    }

    fun updateQuietWindow(startMinute: Int, endMinute: Int) {
        quietStartMinute = startMinute; put(K.quietStartMinute, startMinute)
        quietEndMinute = endMinute; put(K.quietEndMinute, endMinute)
    }

    /** The app-lock gate reads [biometricUnlock]; nothing else may write it. */
    fun updateBiometricUnlock(v: Boolean) { biometricUnlock = v; put(K.biometricUnlock, v) }

    fun updateLastSecurityCheck(millis: Long) {
        lastSecurityCheckMillis = millis; put(K.lastSecurityCheckMillis, millis)
    }
    fun updateMemory(v: Boolean) { memory = v; put(K.memory, v) }
    fun updateAssistantAvatar(v: AssistantAvatarStyle) {
        assistantAvatar = v
        put(K.assistantAvatar, v.id)
    }
    // Accessibility
    /** Live stage during a slider drag: memory only, no disk write per frame.
     *  The commit lands once in [updateFontScale] on release. */
    private fun validFontScale(v: Float): Float =
        if (v.isFinite()) v.coerceIn(0.85f, 1.30f) else 1f
    fun stageFontScale(v: Float) { fontScale = validFontScale(v) }
    fun updateFontScale(v: Float) {
        fontScale = validFontScale(v)
        put(K.fontScale, fontScale)
    }
    fun updateHighContrast(v: Boolean) { highContrast = v; put(K.highContrast, v) }
    fun updateReduceMotion(v: Boolean) { reduceMotion = v; put(K.reduceMotion, v) }
    fun updateScreenReaderHints(v: Boolean) { screenReaderHints = v; put(K.screenReaderHints, v) }
    fun updateHaptics(v: Boolean) { haptics = v; put(K.haptics, v) }

    /** Clamped so a corrupt pref cannot make the engine shout or whisper. */
    fun updateTtsRate(v: Float) {
        ttsRate = v.coerceIn(0.5f, 2.0f)
        put(K.ttsRate, ttsRate)
    }

    fun updateTtsPitch(v: Float) {
        ttsPitch = v.coerceIn(0.5f, 2.0f)
        put(K.ttsPitch, ttsPitch)
    }

    // ---- Search history ----------------------------------------------------
    /** Record one submitted query. Repeating a query moves it to the top
     *  instead of duplicating it; the log never grows past 50. */
    fun recordSearch(raw: String) {
        val q = raw.trim()
        if (q.length < 2) return
        val next = (listOf(SearchEntry(q, System.currentTimeMillis())) +
            searchHistory.filterNot { it.query.equals(q, ignoreCase = true) })
            .take(50)
        searchHistory = next
        put(K.searchHistory, encodeSearchHistory(next))
    }

    fun removeSearch(query: String) {
        val next = searchHistory.filterNot { it.query == query }
        searchHistory = next
        put(K.searchHistory, encodeSearchHistory(next))
    }

    fun clearSearchHistory() {
        searchHistory = emptyList()
        put(K.searchHistory, "")
    }

    private fun encodeSearchHistory(rows: List<SearchEntry>): String = runCatching {
        org.json.JSONArray().apply {
            rows.forEach { row ->
                put(org.json.JSONObject().put("q", row.query).put("at", row.atMillis))
            }
        }.toString()
    }.getOrDefault("")

    private fun decodeSearchHistory(raw: String): List<SearchEntry> = runCatching {
        if (raw.isBlank()) return@runCatching emptyList()
        val arr = org.json.JSONArray(raw)
        (0 until arr.length()).mapNotNull { i ->
            val o = arr.optJSONObject(i) ?: return@mapNotNull null
            val q = o.optString("q").trim()
            if (q.isEmpty()) null else SearchEntry(q, o.optLong("at"))
        }
    }.getOrDefault(emptyList())
}
