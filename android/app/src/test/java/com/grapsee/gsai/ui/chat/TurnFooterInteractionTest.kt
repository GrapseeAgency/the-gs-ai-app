package com.grapsee.gsai.ui.chat

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.TheGsAiTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w320dp-h568dp-mdpi")
class TurnFooterInteractionTest {
    @get:Rule val compose = createComposeRule()

    @Test fun narrowFooterKeepsEveryActionReachableAndFeedbackReversible() {
        val clicks = mutableListOf<String>()
        val verdict = mutableStateOf<String?>(null)
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                Box(Modifier.width(280.dp)) {
                    TurnFooter(
                        stamp = "10:41 AM",
                        verdict = verdict.value,
                        isSpeaking = false,
                        onCopy = { clicks.add("copy") },
                        onRegenerate = { clicks.add("regenerate") },
                        onReadAloud = { clicks.add("read") },
                        onShare = { clicks.add("share") },
                        onFeedback = { verdict.value = it },
                    )
                }
            }
        }
        for (label in listOf("Copy", "Regenerate", "Read aloud", "Share",
            "This answer was helpful", "This answer was not helpful")) {
            compose.onNodeWithContentDescription(label)
                .assertIsDisplayed()
                .assertWidthIsAtLeast(44.dp)
                .assertHeightIsAtLeast(44.dp)
        }
        val copy = compose.onNodeWithContentDescription("Copy")
        val regenerate = compose.onNodeWithContentDescription("Regenerate")
        val helpful = compose.onNodeWithContentDescription("This answer was helpful")
        assertTrue(copy.fetchSemanticsNode().boundsInRoot.right <= regenerate.fetchSemanticsNode().boundsInRoot.left)
        assertTrue(copy.fetchSemanticsNode().boundsInRoot.bottom <= helpful.fetchSemanticsNode().boundsInRoot.top)
        copy.performClick()
        regenerate.performClick()
        compose.onNodeWithContentDescription("Read aloud").performClick()
        compose.onNodeWithContentDescription("Share").performClick()
        assertEquals(listOf("copy", "regenerate", "read", "share"), clicks)
        helpful.performClick()
        assertEquals("up", verdict.value)
        compose.onNodeWithContentDescription("Remove helpful vote").performClick()
        assertEquals(null, verdict.value)
    }
}
