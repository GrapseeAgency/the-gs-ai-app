package com.grapsee.gsai.ui.components

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.TheGsAiTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w320dp-h568dp-mdpi")
class GlassControlInteractionTest {
    @get:Rule val compose = createComposeRule()

    @Test fun standaloneSwitchHasFullHeightAndRealAction() {
        val checked = mutableStateOf(false)
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                GsGlassSwitch(checked.value, { checked.value = it }, Modifier.testTag("glass-switch"))
            }
        }
        compose.onNodeWithTag("glass-switch").assertHeightIsAtLeast(44.dp).performClick()
        assertEquals(true, checked.value)
    }

    @Test fun disabledLadderCannotBeAdjustedThroughSemantics() {
        var changed = false
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                GsTextSizeControl(1f, { changed = true }, {}, enabled = false)
            }
        }
        val ladder = compose.onNodeWithContentDescription("Text size")
        ladder.assertIsNotEnabled()
        assertFalse(ladder.fetchSemanticsNode().config.contains(SemanticsActions.SetProgress))
        assertFalse(changed)
    }

    @Test fun dragBackToStartingRungRestoresValue() {
        val value = mutableStateOf(1f)
        var commits = 0
        compose.setContent {
            TheGsAiTheme(darkTheme = false) {
                Box(Modifier.width(280.dp)) {
                    GsTextSizeControl(value.value, { value.value = it }, { commits++ })
                }
            }
        }
        compose.onNodeWithContentDescription("Text size").performTouchInput {
            val start = Offset(width * 0.05f, height / 2f)
            val end = Offset(width * 0.95f, height / 2f)
            down(start)
            moveTo(end)
            moveTo(start)
            up()
        }
        assertEquals(0.85f, value.value, 0.001f)
        assertEquals(1, commits)
    }
}
