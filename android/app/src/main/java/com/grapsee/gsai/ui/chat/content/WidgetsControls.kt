package com.grapsee.gsai.ui.chat.content

// ---------------------------------------------------------------------------
// Control widgets (0.79.0) — the interactive-control gaps:
//   actions: buttons / copy-to-clipboard / open-link / clickable surfaces
//   panel:   expandable panels / popovers / badges
// Plus the `segmented` form field type in InteractiveWidgets.kt.
// ---------------------------------------------------------------------------

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import com.grapsee.gsai.ui.components.GsButton
import com.grapsee.gsai.ui.components.GsButtonVariant
import com.grapsee.gsai.ui.components.GsGlassRole
import com.grapsee.gsai.ui.components.gsGlass
import com.grapsee.gsai.ui.icons.GsIcons
import com.grapsee.gsai.ui.theme.kineticPress
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.GsTheme
import kotlinx.serialization.Serializable

// --- models -----------------------------------------------------------------

@Serializable
data class ActionButton(
    val label: String = "",
    /** prompt | copy | open */
    val kind: String = "prompt",
    val value: String = "",
    /** filled | tonal | text */
    val style: String = "filled"
)

@Serializable
data class ActionsWidget(val title: String = "", val buttons: List<ActionButton> = emptyList())

@Serializable
data class PanelBadge(val label: String = "", val tone: String = "accent")

@Serializable
data class PanelWidget(
    val title: String = "",
    val summary: String = "",
    val body: String = "",
    val expanded: Boolean = false,
    val badges: List<PanelBadge> = emptyList(),
    /** Non-blank shows a "More info" button that reveals this text in a popover. */
    val popover: String = ""
)

@Serializable
data class VoiceWidget(
    val title: String = "",
    /** Optional prompt the mic session starts from. */
    val prompt: String = "",
    /** Short line under the button. */
    val hint: String = ""
)

/**
 * Voice entry provided by the host screen. Null means the build has no voice
 * route wired — the card then says so instead of pretending to listen.
 */
val LocalVoiceLauncher = androidx.compose.runtime.staticCompositionLocalOf<(() -> Unit)?> { null }

// --- voice ------------------------------------------------------------------

@Composable
fun VoiceWidgetView(w: VoiceWidget, onSendPrompt: ((String) -> Unit)? = null) {
    val c = GsTheme.colors
    val launch = LocalVoiceLauncher.current
    WidgetCardShell(w.title, "voice") {
        Column(
            Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 4.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Box(
                Modifier
                    .size(66.dp)
                    .then(if (launch != null) Modifier.kineticPress()
                        .background(c.accent, androidx.compose.foundation.shape.CircleShape)
                        .clickable(role = Role.Button, onClickLabel = "Start voice") { launch.invoke() }
                    else Modifier.gsGlass(GsGlassRole.InlineLabel, androidx.compose.foundation.shape.CircleShape)),
                contentAlignment = Alignment.Center
            ) {
                androidx.compose.material3.Icon(
                    imageVector = com.grapsee.gsai.ui.icons.GsIcons.Mic,
                    contentDescription = "Start voice",
                    tint = if (launch != null) c.onAccent else c.textTertiary,
                    modifier = Modifier.size(28.dp)
                )
            }
            Text(
                if (launch != null) "Tap to talk" else "Voice unavailable on this build",
                style = MaterialTheme.typography.bodyMedium,
                color = c.textPrimary,
                modifier = Modifier.padding(top = 8.dp)
            )
            Text(
                if (launch == null) "Voice entry is unavailable here." else
                    w.hint.ifBlank { "Open voice to speak your request." },
                style = MaterialTheme.typography.labelSmall,
                color = c.textTertiary,
                modifier = Modifier.padding(top = 2.dp)
            )
            if (launch == null && w.prompt.isNotBlank() && onSendPrompt != null) {
                TextButton(onClick = { onSendPrompt(w.prompt) }) {
                    Text("Ask by text instead", style = MaterialTheme.typography.labelMedium)
                }
            }
        }
    }
}

// --- actions ----------------------------------------------------------------

/** Generated links are external web destinations, never arbitrary app intents. */
internal fun widgetWebUrl(raw: String): String? {
    val value = raw.trim()
    val uri = runCatching { java.net.URI(value) }.getOrNull() ?: return null
    if (uri.scheme?.lowercase(java.util.Locale.ROOT) !in setOf("https", "http") ||
        uri.host.isNullOrBlank() || uri.userInfo != null) return null
    return value
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ActionsWidgetView(w: ActionsWidget, onSendPrompt: ((String) -> Unit)? = null) {
    val clipboard = LocalClipboardManager.current
    val uri = LocalUriHandler.current
    var notice by remember(w) { mutableStateOf<String?>(null) }
    WidgetCardShell(w.title, "actions") {
        FlowRow(
            Modifier.fillMaxWidth().padding(top = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            w.buttons.take(8).filter { it.label.isNotBlank() }.forEach { b ->
                val kind = b.kind.lowercase(java.util.Locale.ROOT)
                val value = b.value.ifBlank { b.label }
                val link = if (kind == "open") widgetWebUrl(b.value) else null
                val enabled = when (kind) {
                    "copy" -> value.isNotBlank()
                    "open" -> link != null
                    "prompt" -> onSendPrompt != null && value.isNotBlank()
                    else -> false
                }
                val variant = when (b.style.lowercase(java.util.Locale.ROOT)) {
                    "text" -> GsButtonVariant.Tertiary
                    "tonal" -> GsButtonVariant.Secondary
                    else -> GsButtonVariant.Primary
                }
                GsButton(label = b.label, variant = variant, enabled = enabled, compact = true,
                    leadingIcon = when (kind) {
                        "copy" -> GsIcons.Copy
                        else -> null
                    },
                    onClick = {
                        notice = null
                        when (kind) {
                            "copy" -> {
                                clipboard.setText(AnnotatedString(value))
                                notice = "Copied"
                            }
                            "open" -> link?.let { target ->
                                runCatching { uri.openUri(target) }
                                    .onFailure { notice = "Unable to open this link." }
                            }
                            "prompt" -> onSendPrompt?.invoke(value)
                        }
                    })
            }
        }
        notice?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = GsTheme.colors.textSecondary,
            modifier = Modifier.padding(top = 6.dp)) }
    }
}

// --- panel / popover / badges ----------------------------------------------

@Composable
fun PanelWidgetView(w: PanelWidget) {
    val c = GsTheme.colors
    var expanded by remember(w) { mutableStateOf(w.expanded) }
    var popover by remember(w) { mutableStateOf(false) }
    WidgetCardShell(w.title, "panel") {
        Column(Modifier.padding(top = 4.dp)) {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 44.dp)
                    .then(if (w.body.isNotBlank()) Modifier.kineticPress()
                        .semantics { stateDescription = if (expanded) "Expanded" else "Collapsed" }
                        .clickable(role = Role.Button, onClickLabel = if (expanded) "Hide details" else "Show details") { expanded = !expanded }
                    else Modifier)
                    .padding(vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    w.summary.ifBlank { if (expanded) "Hide details" else "Show details" },
                    style = MaterialTheme.typography.bodyMedium,
                    color = c.textPrimary,
                    fontWeight = FontWeight.Medium,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                if (w.body.isNotBlank()) {
                    androidx.compose.material3.Icon(
                        if (expanded) GsIcons.ChevronDown else GsIcons.ChevronRight,
                        contentDescription = null, tint = c.textPrimary, modifier = Modifier.size(20.dp))
                }
            }

            if (w.badges.isNotEmpty()) {
                Row(
                    Modifier.fillMaxWidth().padding(top = 2.dp).horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    w.badges.take(8).forEach { b ->
                        val tone = when (b.tone.lowercase()) {
                            "success" -> c.success
                            "warning" -> c.warning
                            "danger" -> c.error
                            else -> c.accent
                        }
                        Box(
                            Modifier.clip(RoundedCornerShape(99.dp)).background(tone.copy(alpha = 0.16f))
                                .padding(horizontal = 9.dp, vertical = 3.dp)
                        ) {
                            Text(b.label, style = MaterialTheme.typography.labelSmall, color = tone)
                        }
                    }
                }
            }

            if (w.popover.isNotBlank()) {
                TextButton(onClick = { popover = !popover }) {
                    Text(if (popover) "Hide note" else "More info", style = MaterialTheme.typography.labelMedium)
                }
                if (popover) {
                    Box(
                        Modifier.fillMaxWidth().padding(top = 2.dp)
                            .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(10.dp)).padding(10.dp)
                    ) {
                        Text(w.popover, style = MaterialTheme.typography.bodySmall, color = c.textSecondary)
                    }
                }
            }

            if (expanded && w.body.isNotBlank()) {
                Box(
                    Modifier.fillMaxWidth().padding(top = 8.dp)
                        .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(10.dp)).padding(10.dp)
                ) {
                    Text(w.body, style = MaterialTheme.typography.bodySmall, color = c.textPrimary)
                }
            }
        }
    }
}
