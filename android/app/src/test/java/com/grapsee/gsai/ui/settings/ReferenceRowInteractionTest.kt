package com.grapsee.gsai.ui.settings

import android.content.Context
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.unit.dp
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ApplicationProvider
import com.grapsee.gsai.data.AccountStore
import com.grapsee.gsai.data.SettingsStore
import com.grapsee.gsai.di.ServiceLocator
import com.grapsee.gsai.ui.billing.BillingScreen
import com.grapsee.gsai.ui.navigation.GsRoutes
import com.grapsee.gsai.ui.profile.ProfileScreen
import com.grapsee.gsai.ui.theme.TheGsAiTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Every control the three reference screens promise, pressed, and the
 * preference or route it produced.
 *
 * SettingsModelSelectionTest proves the STORE round-trips. This proves the
 * SCREENS are wired to it: before this file, the model radio held a local
 * `remember` (the tick reset every visit while the store test stayed green),
 * and the hub/privacy/quick-action routes were a claim about source code.
 *
 * Runs in the JVM unit suite (android-app.yml), so it gates every push without
 * a device.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w393dp-h852dp-xxhdpi")
class ReferenceRowInteractionTest {

    @get:Rule val compose = createComposeRule()

    /**
     * Robolectric gives each test a fresh Application, but SettingsStore is a
     * static object hydrated once from prefs. `init` uses the CURRENT field as
     * its fallback, so clearing prefs alone is not a reset — the three keys
     * this suite touches are written back explicitly.
     */
    @Before
    fun resetStore() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        ctx.getSharedPreferences("gs_settings", Context.MODE_PRIVATE)
            .edit().clear().commit()
        SettingsStore.init(ctx)
        SettingsStore.updateRememberChoices(true)
        SettingsStore.updatePreferredModel("pro")
        SettingsStore.updateReasoningEffort("standard")
        SettingsStore.updateAutoDeleteInactive(false)
        SettingsStore.updateDataRetentionMonths(12)
    }

    private fun renderModelScreen(
        onOpenModelDetails: () -> Unit = {},
    ) {
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                AiIntelligenceScreen(
                    onBack = {},
                    onLocalAiRequested = {},
                    onTryComponents = {},
                    onOpenModelDetails = onOpenModelDetails,
                )
            }
        }
    }

    @Test
    @Config(sdk = [34], qualifiers = "w280dp-h360dp-xxhdpi")
    fun compactLargeTextEffortTilesRemainReachable() {
        val scale = SettingsStore.fontScale
        val motion = SettingsStore.reduceAnimations
        try {
            SettingsStore.updateFontScale(1.3f)
            SettingsStore.updateReduceAnimations(true)
            renderModelScreen()
            for ((label, id) in listOf("Minimal" to "minimal", "Light" to "light",
                "Standard" to "standard", "High" to "high")) {
                compose.onNodeWithText(label).performScrollTo().assertIsDisplayed()
                    .assertWidthIsAtLeast(44.dp).assertHeightIsAtLeast(44.dp).performClick()
                assertEquals(id, SettingsStore.reasoningEffort)
            }
            compose.onNodeWithText("Nexly Cloud").performScrollTo().assertIsDisplayed()
            compose.onNodeWithText("On-device").performScrollTo().assertIsDisplayed()
        } finally {
            SettingsStore.updateFontScale(scale)
            SettingsStore.updateReduceAnimations(motion)
        }
    }

    @Test
    fun everyEffortTileWritesThePreferenceAndTheWireMode() {
        renderModelScreen()

        val cases = listOf(
            "Minimal" to ("minimal" to "flash"),
            "Light" to ("light" to "flash"),
            "Standard" to ("standard" to "auto"),
            "High" to ("high" to "thinking"),
        )
        for ((label, expected) in cases) {
            compose.onNodeWithText(label).performScrollTo().performClick()
            compose.waitForIdle()
            assertEquals(
                "$label did not land in the store",
                expected.first,
                SettingsStore.reasoningEffort,
            )
            assertEquals(
                "$label wrote the wrong wire mode",
                expected.second,
                SettingsStore.chatMode(null),
            )
        }
    }

    @Test
    fun everyEffortTileRoundTripsThroughTheWireMode() {
        // Light / Standard / High survive the round trip. Minimal cannot: the
        // wire has three modes and it shares `flash` with Light, so the
        // collapse is asserted rather than pretended away.
        for (effort in listOf("light", "standard", "high")) {
            assertEquals(
                "effort $effort did not survive the round trip",
                effort,
                SettingsStore.effortForMode(SettingsStore.wireModeForEffort(effort)),
            )
        }
        assertEquals(
            "minimal must collapse onto light until the wire gains a fourth mode",
            "light",
            SettingsStore.effortForMode(SettingsStore.wireModeForEffort("minimal")),
        )
    }

    @Test
    fun theModelRadioPersistsMostRecentTap() {
        renderModelScreen()

        compose.onNodeWithText("Nexly Creative").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals("creative", SettingsStore.preferredModel)

        compose.onNodeWithText("Nexly Advanced").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals("advanced", SettingsStore.preferredModel)
    }

    @Test
    fun rememberMyChoicesIsARealSwitchWithARealEffect() {
        renderModelScreen()

        compose.onNodeWithText("Remember my choices").performScrollTo()
        compose.onNodeWithText("Remember my choices").assertIsOn()
        compose.onNodeWithText("Remember my choices").performClick()
        compose.waitForIdle()
        assertFalse(SettingsStore.rememberChoices)
        compose.onNodeWithText("Remember my choices").assertIsOff()

        // With the switch OFF, nothing is written to `mode.new` — that
        // suppression is the only thing the switch controls. The mode of the
        // chat you are about to start still follows the effort you just tapped
        // (and tapping it turned Automatic reasoning off, so the tap is what
        // the next reply uses).
        compose.onNodeWithText("High").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals("high", SettingsStore.reasoningEffort)
        assertEquals("thinking", SettingsStore.chatMode(null))

        compose.onNodeWithText("Remember my choices").performScrollTo().performClick()
        compose.waitForIdle()
        assertTrue(SettingsStore.rememberChoices)
    }

    @Test
    fun automaticReasoningIsARealSwitchThatEffortTapsOverride() {
        // The store is a singleton shared with the tests above, and an effort
        // tap now switches Auto off — so this test states its starting point
        // instead of inheriting one.
        SettingsStore.updateAutoSelectModel(true)
        renderModelScreen()

        // The backend chooses the provider model, but the wire mode is the
        // app's to send, so this switch is real: ON sends `auto`.
        compose.onNodeWithText("Automatic reasoning").performScrollTo().assertIsOn()
        compose.onNodeWithText("Automatic reasoning").performClick()
        compose.waitForIdle()
        assertFalse(SettingsStore.autoSelectModel)
        compose.onNodeWithText("Automatic reasoning").assertIsOff()

        // An explicit effort tap is a manual override: leaving Auto on would
        // send `auto` and make the tap invisible.
        SettingsStore.updateAutoSelectModel(true)
        compose.waitForIdle()
        compose.onNodeWithText("Minimal").performScrollTo().performClick()
        compose.waitForIdle()
        assertFalse(SettingsStore.autoSelectModel)
        assertEquals("minimal", SettingsStore.reasoningEffort)
        assertEquals("flash", SettingsStore.chatMode(null))
    }

    @Test
    fun resetAsksFirstThenRestoresTheRecommendedDefaults() {
        SettingsStore.updatePreferredModel("creative")
        SettingsStore.updateRememberChoices(false)
        SettingsStore.updateReasoningEffort("high")
        renderModelScreen()

        compose.onNodeWithText("Reset to default").performScrollTo().performClick()
        // The row opens the repo's confirm dialog; the reset is the confirmation.
        compose.onNodeWithText("Reset").performClick()
        compose.waitForIdle()

        assertEquals("pro", SettingsStore.preferredModel)
        assertTrue(SettingsStore.rememberChoices)
        assertEquals("standard", SettingsStore.reasoningEffort)
        assertEquals("auto", SettingsStore.chatMode(null))
    }

    @Test
    fun viewModelDetailsFiresItsRoute() {
        var opened = 0
        renderModelScreen(onOpenModelDetails = { opened += 1 })

        compose.onNodeWithText("View model details").performScrollTo().performClick()
        assertEquals(1, opened)
    }

    @Test
    fun thePrivacyHubRowOpensPrivacyControls() {
        var route: String? = null
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                SettingsHubScreen(onBack = {}, onNavigate = { route = it })
            }
        }

        compose.onNodeWithText("Privacy Settings").performScrollTo().performClick()
        assertEquals(GsRoutes.SETTINGS_PRIVACY, route)
    }

    @Test
    fun theLanguageHubRowOpensItsOwnPage() {
        var route: String? = null
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                SettingsHubScreen(onBack = {}, onNavigate = { route = it })
            }
        }

        compose.onNodeWithText("Language").performScrollTo().performClick()
        assertEquals(
            "the hub's Language row must not reroute to Appearance any more",
            GsRoutes.SETTINGS_LANGUAGE,
            route,
        )
    }

    @Test
    fun theLanguagePageStatesWhatIsRealAndOpensSpeechSettings() {
        var speechSettingsOpened = 0
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                LanguageSettingsScreen(
                    onBack = {},
                    onOpenSpeechSettings = { speechSettingsOpened += 1 },
                )
            }
        }

        compose.onNodeWithText("App language").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("English (UK)").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Answer language").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Match my message").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Speech settings").performScrollTo().performClick()
        assertEquals("the speech row must reach the system settings", 1, speechSettingsOpened)
    }

    @Test
    fun profileNameOpensTheIdentityEditor() {
        var route: String? = null
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                ProfileScreen(onNavigate = { route = it }, onBack = {})
            }
        }

        compose.onNodeWithText("Name").performScrollTo().performClick()
        assertEquals(GsRoutes.SETTINGS_IDENTITY, route)
    }

    @Test
    fun identityEditorSavesNameAndEmail() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        AccountStore.setDisplayName(ctx, "Old Name")
        AccountStore.setEmail(ctx, "old@grapsee.com")
        var back = 0

        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                IdentitySettingsScreen(onBack = { back += 1 })
            }
        }

        compose.onNodeWithTag("identity-name").performTextReplacement("Arafat Khan")
        compose.onNodeWithTag("identity-email").performTextReplacement("arafat@grapsee.com")
        compose.onNodeWithText("Save").performScrollTo().performClick()
        compose.waitForIdle()

        assertEquals("Arafat Khan", AccountStore.displayName(ctx))
        assertEquals("arafat@grapsee.com", AccountStore.email(ctx))
        assertEquals("Save must close the editor", 1, back)
    }

    @Test
    fun billingOffersTheSubscriptionPage() {
        var opened = 0
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                BillingScreen(onBack = {}, onOpenSubscription = { opened += 1 })
            }
        }

        // The footnote names Subscription & Usage; the page must offer it.
        compose.onNodeWithText("Subscription & Usage").performScrollTo().performClick()
        assertEquals(1, opened)
    }

    @Test
    fun theChatHistoryRowOpensTheSearchPage() {
        val routes = mutableListOf<String>()
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                PrivacySettingsScreen(onBack = {}, onNavigate = { routes += it })
            }
        }

        compose.onNodeWithText("Chat History").performScrollTo().performClick()
        assertEquals(listOf(GsRoutes.CHAT_SEARCH), routes)
    }

    @Test
    fun privacyHandsExportRetentionAndDeleteToTheOwnerPage() {
        val routes = mutableListOf<String>()
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                PrivacySettingsScreen(onBack = {}, onNavigate = { routes += it })
            }
        }

        compose.onNodeWithText("Export Your Data").performScrollTo().performClick()
        compose.onNodeWithText("Delete Your Account").performScrollTo().performClick()
        compose.onNodeWithText("Data Retention").performScrollTo().performClick()

        assertEquals(
            listOf(GsRoutes.SETTINGS_DATA, GsRoutes.SETTINGS_DATA, GsRoutes.SETTINGS_DATA),
            routes,
        )
    }

    /**
     * The spec's cheap gate on "Model Preferences is in one view": the third
     * group's header must be visible at 393x852 WITHOUT scrolling. If a future
     * change grows the model list or the effort tiles, this fails here rather
     * than being discovered in a capture.
     */
    @Test
    fun modelPreferencesIsInOneViewAtSheetSize() {
        renderModelScreen()
        compose.onNodeWithText("Model Preferences").assertIsDisplayed()
    }

    @Test
    fun dataExportFormatIsARadioGroup() {
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                DataExportAccountDeletionScreen(onBack = {})
            }
        }

        compose.onNodeWithTag("export-format-json").assertIsSelected()
        compose.onNodeWithTag("export-format-pdf").performScrollTo().performClick()
        compose.onNodeWithTag("export-format-pdf").assertIsSelected()
        compose.onNodeWithTag("export-format-json").assertIsNotSelected()
    }

    @Test
    fun dataExportRetentionAndDeleteGateAreLive() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        // The toggle and the period chooser run the real purge, so the service
        // graph the app boots must exist in this harness too.
        ServiceLocator.init(ctx)
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                DataExportAccountDeletionScreen(onBack = {})
            }
        }

        compose.onNodeWithText("Auto-Delete Inactive Data")
            .performScrollTo()
            .performClick()
        assertTrue(SettingsStore.autoDeleteInactive)

        compose.onNodeWithText("12 months").performScrollTo().performClick()
        compose.onNodeWithText("24 months").performClick()
        assertEquals(24, SettingsStore.dataRetentionMonths)

        compose.onNodeWithText("Delete Account")
            .performScrollTo()
            .assertIsNotEnabled()
        compose.onNodeWithText(
            "I understand that this action is permanent and I want to delete my account."
        ).performClick()
        compose.onNodeWithText("Delete Account").assertIsEnabled()
    }
}
