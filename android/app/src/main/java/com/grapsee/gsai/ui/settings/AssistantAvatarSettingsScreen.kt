package com.grapsee.gsai.ui.settings

import com.grapsee.gsai.ui.components.argentComponentBorder

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import com.grapsee.gsai.ui.components.gsGlass
import com.grapsee.gsai.ui.theme.kineticPress
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.data.AssistantAvatarStyle
import com.grapsee.gsai.data.SettingsStore
import com.grapsee.gsai.ui.components.GsBotAvatar
import com.grapsee.gsai.ui.components.GsGlassRole
import com.grapsee.gsai.ui.components.RefFootnote
import com.grapsee.gsai.ui.components.RefSection
import com.grapsee.gsai.ui.components.RefSettingsPage
import com.grapsee.gsai.ui.theme.GsTheme

/** A real, persisted choice used by every assistant avatar in the chat UI. */
@Composable
fun AssistantAvatarSettingsScreen(onBack: () -> Unit) {
    val colors = GsTheme.colors

    RefSettingsPage(
        title = "Bot avatar",
        subtitle = "Choose how Nexly appears in your chats.",
        onBack = onBack,
    ) {
        RefSection(label = "Assistant identity", role = GsGlassRole.CardLight) {
            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    text = "Pick one of the four bot avatars. Your choice updates assistant replies and is saved on this device.",
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.textSecondary,
                )
                BoxWithConstraints(Modifier.fillMaxWidth()) {
                val columns = if (maxWidth >= 260.dp && LocalDensity.current.fontScale <= 1.3f) 2 else 1
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                AssistantAvatarStyle.entries.chunked(columns).forEach { rowStyles ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        rowStyles.forEach { style ->
                            val selected = SettingsStore.assistantAvatar == style
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 138.dp)
                                    .kineticPress()
                                    .gsGlass(GsGlassRole.CompactControl, RoundedCornerShape(18.dp))
                                    .then(if (selected) Modifier.border(2.dp, colors.accentStrong, RoundedCornerShape(18.dp)) else Modifier)
                                    .selectable(
                                        selected = selected,
                                        role = Role.RadioButton,
                                        onClick = { SettingsStore.updateAssistantAvatar(style) },
                                    )
                                    .padding(horizontal = 8.dp, vertical = 12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                GsBotAvatar(style = style, size = 58.dp, animate = selected)
                                Text(
                                    text = style.label,
                                    style = MaterialTheme.typography.titleSmall,
                                    color = colors.textPrimary,
                                    textAlign = TextAlign.Center,
                                )
                                Text(
                                    text = if (selected) "Selected" else "Tap to select",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (selected) colors.accentStrong else colors.textSecondary,
                                    textAlign = TextAlign.Center,
                                )
                            }
                        }
                    }
                }
                }
                }
            }
        }
        Spacer(Modifier.height(10.dp))
        RefFootnote("The selected avatar appears beside assistant replies across all chats.")
    }
}
