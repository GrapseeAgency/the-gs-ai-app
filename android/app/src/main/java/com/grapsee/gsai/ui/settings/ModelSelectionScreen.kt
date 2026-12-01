package com.grapsee.gsai.ui.settings

import com.grapsee.gsai.ui.components.argentComponentBorder

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.platform.LocalDensity
import com.grapsee.gsai.ui.components.gsGlass
import com.grapsee.gsai.ui.components.gsTonalWell
import com.grapsee.gsai.ui.components.gsTonalWellInk
import com.grapsee.gsai.ui.theme.kineticPress
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.ui.draw.shadow
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.grapsee.gsai.data.GsModel
import com.grapsee.gsai.data.ModelRouter
import com.grapsee.gsai.data.SettingsStore
import com.grapsee.gsai.ui.components.GsGlassRole
import com.grapsee.gsai.ui.components.GsMetallicAutoControl
import com.grapsee.gsai.ui.components.GsWellTone
import com.grapsee.gsai.ui.components.RefCard
import com.grapsee.gsai.ui.components.RefFootnote
import com.grapsee.gsai.ui.components.RefGroupHeader
import com.grapsee.gsai.ui.components.RefSettingsPage
import com.grapsee.gsai.ui.components.RefWellTile
import com.grapsee.gsai.ui.icons.GsIcons
import com.grapsee.gsai.ui.theme.GsFonts
import com.grapsee.gsai.ui.theme.GsTheme
import com.grapsee.gsai.ui.theme.LocalGsIsDark

/**
 * Model Selection — docs/reference/pending/model-selection-v2.png.
 *
 * The reference's inventory, in its order: the four-tab capability bar, the
 * "Available Models" list with the Recommended card lit, the Reasoning Effort
 * control, the Auto Select row and the Continue action.
 *
 * WHAT EACH CONTROL DOES (see [com.grapsee.gsai.data.ModelRouter] for the rule):
 *  - a tab filters the model-profile list by declared capabilities;
 *  - picking a card stores a preference and moves the effort chip to that
 *    profile's default; the backend currently ignores the client model ID;
 *  - the effort control writes the server-supported mode for the next reply;
 *  - Automatic reasoning ON sends `auto`; OFF maps the selected effort to the
 *    wire mode. The GS server selects the compatible provider model per request.
 */
@Composable
fun ModelSelectionScreen(
    onBack: () -> Unit,
    onContinue: () -> Unit,
    /** Injectable for the JVM suite: the persisted ids are the real contract. */
    preferred: String = SettingsStore.preferredModel,
    effort: String = SettingsStore.reasoningEffort,
    autoSelect: Boolean = SettingsStore.autoSelectModel,
    onPreferred: (String) -> Unit = { SettingsStore.updatePreferredModel(it) },
    onEffort: (String) -> Unit = { SettingsStore.updateReasoningEffort(it) },
    onAutoSelect: (Boolean) -> Unit = { SettingsStore.updateAutoSelectModel(it) },
) {
    var tab = androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf("all") }
    val shown = GsModel.entries.filter { tab.value == "all" || tab.value in it.capabilities }
    val selected = GsModel.byId(preferred)

    RefSettingsPage(
        title = "Model Selection",
        subtitle = "Save a model preference and set reasoning effort.",
        onBack = onBack,
    ) {
        ModelTabs(selected = tab.value, onSelect = { tab.value = it })
        Spacer(Modifier.height(4.dp))

        RefGroupHeader(
            title = "Available Models",
            trailing = { RecommendedCaption() },
        )
        Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
            shown.forEach { model ->
                ModelCard(
                    model = model,
                    isSelected = model == selected,
                    onClick = { onPreferred(model.id) },
                )
            }
        }
        RefFootnote("The model choice is saved as a preference; the GS server currently selects the model for each request.")

        Spacer(Modifier.height(18.dp))
        ReasoningBlock(
            selectedEffort = effort,
            autoSelect = autoSelect,
            onEffort = onEffort,
            onAutoSelect = onAutoSelect,
        )

        Spacer(Modifier.height(18.dp))
        ContinueButton(onClick = onContinue)
        Spacer(Modifier.height(6.dp))
    }
}

// ---------------------------------------------------------------------------
// Tabs
// ---------------------------------------------------------------------------

private data class ModelTab(val id: String, val label: String, val icon: androidx.compose.ui.graphics.vector.ImageVector)

private val MODEL_TABS = listOf(
    ModelTab("all", "All", GsIcons.Sparkles),
    ModelTab("text", "Text", GsIcons.MessageCircleMore),
    ModelTab("vision", "Vision", GsIcons.Eye),
    ModelTab("code", "Code", GsIcons.Code),
)

@Composable
private fun ModelTabs(selected: String, onSelect: (String) -> Unit) {
    val colors = GsTheme.colors
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = if (maxWidth < 280.dp || LocalDensity.current.fontScale > 1.25f) 2 else 4
        Column(
            Modifier.fillMaxWidth()
                .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(18.dp))
                .padding(4.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            MODEL_TABS.chunked(columns).forEach { tabs ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    tabs.forEach { item ->
                        val active = item.id == selected
                        val shape = RoundedCornerShape(15.dp)
                        Column(
                            modifier = Modifier.weight(1f)
                                .testTag("model-tab-${item.id}")
                                .heightIn(min = 60.dp)
                                .kineticPress()
                                .then(if (active) Modifier.background(colors.accentSoft, shape)
                                    .border(1.dp, colors.accentStrong.copy(alpha = 0.55f), shape)
                                    else Modifier)
                                .selectable(selected = active, role = Role.Tab, onClick = { onSelect(item.id) })
                                .padding(horizontal = 4.dp, vertical = 5.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(
                                Modifier.size(34.dp).gsGlass(GsGlassRole.CompactControl, CircleShape, metalEdge = !active),
                                contentAlignment = Alignment.Center,
                            ) {
                                androidx.compose.material3.Icon(
                                    item.icon, contentDescription = null,
                                    tint = if (active) colors.accentStrong else colors.textPrimary,
                                    modifier = Modifier.size(20.dp),
                                )
                            }
                            Spacer(Modifier.height(2.dp))
                            androidx.compose.material3.Text(
                                item.label, fontSize = 11.sp, fontFamily = GsFonts.Product,
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                                color = colors.textPrimary,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RecommendedCaption() {
    val colors = GsTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        androidx.compose.material3.Icon(
            GsIcons.Sparkles,
            contentDescription = null,
            tint = colors.accentStrong,
            modifier = Modifier.size(11.dp),
        )
        Spacer(Modifier.width(4.dp))
        androidx.compose.material3.Text(
            "Recommended",
            fontSize = 10.5.sp,
            fontFamily = GsFonts.Product,
            color = colors.accent,
        )
    }
}

// ---------------------------------------------------------------------------
// Model card
// ---------------------------------------------------------------------------

private fun GsModel.tone(): GsWellTone = when (this) {
    GsModel.PRO -> GsWellTone.Lilac
    GsModel.LITE -> GsWellTone.Peach
    GsModel.VISION -> GsWellTone.Blue
    GsModel.CODE -> GsWellTone.Mint
}

private fun GsModel.glyph() = when (this) {
    GsModel.PRO -> GsIcons.Sparkles
    GsModel.LITE -> GsIcons.Leaf
    GsModel.VISION -> GsIcons.Eye
    GsModel.CODE -> GsIcons.Code
}

private fun GsModel.description(): String = when (this) {
    GsModel.PRO -> "Our most capable model. Great for complex tasks, creative work and deep analysis."
    GsModel.LITE -> "Fast, efficient and perfect for everyday questions and quick tasks."
    GsModel.VISION -> "Advanced image understanding and multimodal capabilities."
    GsModel.CODE -> "Specialized for programming, debugging and technical tasks."
}

private fun GsModel.tags(): List<String> = when (this) {
    GsModel.PRO -> listOf("Best for complex tasks", "Creative", "Balanced")
    GsModel.LITE -> listOf("Fast", "Efficient", "Everyday")
    GsModel.VISION -> listOf("Image", "Vision", "Multimodal")
    GsModel.CODE -> listOf("Coding", "Debugging", "Technical")
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ModelCard(model: GsModel, isSelected: Boolean, onClick: () -> Unit) {
    val colors = GsTheme.colors
    val dark = LocalGsIsDark.current
    val tint = model.tone()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .testTag("model-card-${model.id}")
            .kineticPress()
            .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(20.dp), metalEdge = !isSelected)
            .then(if (isSelected) Modifier
                .background(colors.accentSoft.copy(alpha = 0.35f), RoundedCornerShape(20.dp))
                .border(1.2.dp, colors.accentStrong.copy(alpha = 0.65f), RoundedCornerShape(20.dp))
                else Modifier)
            .selectable(
                selected = isSelected,
                role = Role.RadioButton,
                onClick = onClick,
            )
            .padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.Top,
    ) {
        RefWellTile(model.glyph(), tint, 38.dp)
        Spacer(Modifier.width(11.dp))
        Column(Modifier.weight(1f)) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                androidx.compose.material3.Text(
                    model.title,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = GsFonts.Product,
                    color = colors.textPrimary,
                )
                if (model == GsModel.PRO) {
                    RecommendedPill()
                }
            }
            Spacer(Modifier.height(2.dp))
            androidx.compose.material3.Text(
                model.description(),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontFamily = GsFonts.Product,
                color = colors.textTertiary,
            )
            Spacer(Modifier.height(7.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(5.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                model.tags().take(3).forEach { ModelTag(it) }
            }
        }
        Spacer(Modifier.width(8.dp))
        ModelRadio(isSelected)
    }
}

@Composable
private fun RecommendedPill() {
    val colors = GsTheme.colors
    Box(
        Modifier
            .background(colors.accentSoft, RoundedCornerShape(999.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp),
    ) {
        androidx.compose.material3.Text(
            "Recommended",
            fontSize = 10.5.sp,
            fontFamily = GsFonts.Product,
            color = colors.accentStrong,
        )
    }
}

@Composable
private fun ModelTag(label: String) {
    val colors = GsTheme.colors
    Box(
        Modifier
            .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(7.dp), metalEdge = false)
            .padding(horizontal = 6.dp, vertical = 3.dp),
    ) {
        androidx.compose.material3.Text(
            label,
            fontSize = 10.5.sp,
            fontFamily = GsFonts.Product,
            color = colors.textSecondary,
            maxLines = 1,
        )
    }
}

@Composable
private fun ModelRadio(isSelected: Boolean) {
    val colors = GsTheme.colors
    Box(
        Modifier
            .size(26.dp)
            .then(if (isSelected) Modifier.background(colors.accent, CircleShape)
                else Modifier.gsGlass(GsGlassRole.CompactControl, CircleShape)),
        contentAlignment = Alignment.Center,
    ) {
        if (isSelected) {
            androidx.compose.material3.Icon(
                GsIcons.Check,
                contentDescription = null,
                tint = colors.onAccent,
                modifier = Modifier.size(17.dp),
            )
        }
    }
}

// ---------------------------------------------------------------------------
// Reasoning effort + auto select
// ---------------------------------------------------------------------------

private data class EffortOption(val id: String, val label: String)

private val EFFORT_OPTIONS = listOf(
    EffortOption("minimal", "Minimal"),
    EffortOption("low", "Low"),
    EffortOption("standard", "Medium"),
    EffortOption("high", "High"),
)

@Composable
private fun ReasoningBlock(
    selectedEffort: String,
    autoSelect: Boolean,
    onEffort: (String) -> Unit,
    onAutoSelect: (Boolean) -> Unit,
) {
    val colors = GsTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        androidx.compose.material3.Icon(
            GsIcons.Brain,
            contentDescription = null,
            tint = colors.textSecondary,
            modifier = Modifier.size(14.dp),
        )
        Spacer(Modifier.width(8.dp))
        androidx.compose.material3.Text(
            "Reasoning Effort",
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = GsFonts.Product,
            color = colors.textPrimary,
        )
    }
    Spacer(Modifier.height(3.dp))
    androidx.compose.material3.Text(
        "Control how much time and thought the model spends on its response.",
        fontSize = 10.5.sp,
        lineHeight = 12.sp,
        fontFamily = GsFonts.Product,
        color = colors.textTertiary,
    )
    Spacer(Modifier.height(9.dp))
    EffortSegments(selectedEffort, onEffort)

    Spacer(Modifier.height(14.dp))
    RefCard(role = GsGlassRole.CardLight, shape = RoundedCornerShape(20.dp), padding = PaddingValues(0.dp)) {
        AutoSelectRow(
            checked = autoSelect,
            onCheckedChange = onAutoSelect,
        )
    }
}

/**
 * The mock's Auto Select glyph: a single four-point sparkle with a small
 * filled dot to its upper left and a small ring at its lower right
 * (model-selection-v2, Auto Select tile). No single icon in [GsIcons] composes
 * that, so the tile draws the three marks in the same wash circle
 * [RefWellTile] paints. Offsets are measured off the mock: dot −6.0, −3.4dp
 * and ring +5.6, +5.4dp from the tile center.
 */
@Composable
private fun AutoSelectTile() {
    val tone = GsWellTone.Lilac
    val ink = gsTonalWellInk(tone)
    Box(
        modifier = Modifier
            .size(34.dp)
            .gsTonalWell(tone, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        androidx.compose.material3.Icon(
            GsIcons.Sparkle,
            contentDescription = null,
            tint = ink,
            modifier = Modifier
                .size(34.dp * 0.46f)
                .offset(x = (-1).dp),
        )
        Box(
            Modifier
                .offset(x = (-6).dp, y = (-3.4).dp)
                .size(3.2.dp)
                .background(ink, CircleShape),
        )
        Box(
            Modifier
                .offset(x = 5.6.dp, y = 5.4.dp)
                .size(5.5.dp)
                .border(1.4.dp, ink, CircleShape),
        )
    }
}

@Composable
private fun EffortSegments(selected: String, onSelect: (String) -> Unit) {
    val colors = GsTheme.colors
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = if (maxWidth < 288.dp || LocalDensity.current.fontScale > 1.25f) 2 else 4
        Column(
            modifier = Modifier.fillMaxWidth()
                .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(22.dp))
                .padding(4.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            EFFORT_OPTIONS.chunked(columns).forEach { options ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    options.forEach { option ->
                        val active = ModelRouter.matchesEffort(selected, option.id)
                        Box(
                            Modifier.weight(1f)
                                .testTag("effort-${option.id}")
                                .heightIn(min = 44.dp)
                                .kineticPress()
                                .then(if (active) Modifier.background(colors.accent, RoundedCornerShape(999.dp))
                                    else Modifier.gsGlass(GsGlassRole.CompactControl, RoundedCornerShape(999.dp)))
                                .selectable(selected = active, role = Role.Tab, onClick = { onSelect(option.id) })
                                .padding(horizontal = 4.dp, vertical = 8.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            androidx.compose.material3.Text(
                                option.label, fontSize = 12.sp, fontFamily = GsFonts.Product,
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (active) colors.onAccent else colors.textPrimary,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AutoSelectRow(checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    val colors = GsTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .testTag("auto-select-row")
            .heightIn(min = 64.dp)
            .kineticPress()
            .toggleable(
                value = checked,
                role = Role.Switch,
                onValueChange = onCheckedChange,
            )
            .padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AutoSelectTile()
        Spacer(Modifier.width(11.dp))
        Column(Modifier.weight(1f)) {
            androidx.compose.material3.Text(
                "Automatic reasoning",
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium,
                fontFamily = GsFonts.Product,
                color = colors.textPrimary,
            )
            Spacer(Modifier.height(1.dp))
            androidx.compose.material3.Text(
                "Send Auto reasoning mode; the GS server routes the message to a compatible model.",
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontFamily = GsFonts.Product,
                color = colors.textSecondary,
            )
        }
        Spacer(Modifier.width(8.dp))
        GsMetallicAutoControl(checked = checked)
    }
}

/** The switch row is one switch target, not a row with a switch inside it. */
@Composable
private fun ContinueButton(onClick: () -> Unit) {
    val colors = GsTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .testTag("model-continue")
            .heightIn(min = 48.dp)
            .kineticPress()
            .background(
                Brush.horizontalGradient(
                    listOf(colors.accent.copy(alpha = 0.78f), colors.accent)
                ),
                RoundedCornerShape(999.dp),
            )
            .argentComponentBorder(RoundedCornerShape(999.dp), Color.White.copy(alpha = 0.40f))
            .clickable(role = Role.Button, onClickLabel = "Continue", onClick = onClick)
            .padding(vertical = 13.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        androidx.compose.material3.Icon(
            GsIcons.Sparkles,
            contentDescription = null,
            tint = colors.onAccent,
            modifier = Modifier.size(18.dp),
        )
        Spacer(Modifier.width(7.dp))
        androidx.compose.material3.Text(
            "Continue",
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = GsFonts.Product,
            color = colors.onAccent,
        )
        Spacer(Modifier.width(7.dp))
        androidx.compose.material3.Icon(
            GsIcons.ArrowRight,
            contentDescription = null,
            tint = colors.onAccent,
            modifier = Modifier.size(18.dp),
        )
    }
}
