package com.grapsee.gsai.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.remember
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.GsMotion
import com.grapsee.gsai.ui.theme.GsRadius
import com.grapsee.gsai.ui.theme.GsSpacing
import com.grapsee.gsai.ui.theme.GsTheme
import com.grapsee.gsai.ui.theme.kineticPress

/**
 * AERUO KINETIC — the button hierarchy.
 *
 * One dominant action (Primary) → supporting actions (Secondary) → contextual
 * actions (Tertiary). Destructive is reserved for irreversible operations.
 * Pills are NOT used here: buttons are structured controls with GsRadius.md.
 */

enum class GsButtonVariant { Primary, Secondary, Tertiary, Destructive }

@Composable
fun GsButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: GsButtonVariant = GsButtonVariant.Primary,
    enabled: Boolean = true,
    compact: Boolean = false,
    leadingIcon: ImageVector? = null,
) {
    val colors = GsTheme.colors
    val (container, content, borderStroke) = when (variant) {
        GsButtonVariant.Primary ->
            Triple(colors.accent, colors.onAccent, null)
        GsButtonVariant.Secondary ->
            Triple(colors.raisedSurface, colors.textPrimary, BorderStroke(1.dp, colors.border))
        GsButtonVariant.Tertiary ->
            Triple(colors.appBackground.copy(alpha = 0f), colors.accent, null)
        GsButtonVariant.Destructive ->
            Triple(colors.error, colors.onError, null)
    }
    val interaction = remember { MutableInteractionSource() }
    val press = if (enabled) Modifier.kineticPress(interaction) else Modifier
    val useGlass = variant == GsButtonVariant.Secondary && enabled
    Surface(
        modifier = modifier
            .then(press)
            .alpha(if (enabled) 1f else if (com.grapsee.gsai.data.SettingsStore.highContrast) 0.75f else 0.45f)
            .heightIn(min = 44.dp)
            .let { if (useGlass) it.gsGlass(GsGlassRole.CompactControl, GsRadius.mdShape()) else it }
            .semantics { contentDescription = label },
        shape = GsRadius.mdShape(),
        color = if (useGlass) androidx.compose.ui.graphics.Color.Transparent else container,
        contentColor = content,
        border = if (enabled) null else borderStroke,
        onClick = onClick,
        enabled = enabled,
        interactionSource = interaction,
    ) {
        Row(
            modifier = Modifier.heightIn(min = 44.dp).padding(
                horizontal = if (compact) GsSpacing.control else GsSpacing.m,
                vertical = if (compact) GsSpacing.xs + 2.dp else GsSpacing.s + 4.dp,
            ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            if (leadingIcon != null) {
                Icon(
                    leadingIcon,
                    contentDescription = null,
                    modifier = Modifier.size(if (compact) 18.dp else 20.dp),
                )
                Spacer(Modifier.width(GsSpacing.s))
            }
            Text(
                text = label,
                style = GsTheme.textStyles.button,
                modifier = Modifier.weight(1f, fill = false),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
        }
    }
}

/** Circular 44dp icon button — secondary by default (supports the touch-target rule). */
@Composable
fun GsIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: GsButtonVariant = GsButtonVariant.Secondary,
    enabled: Boolean = true,
    iconTint: androidx.compose.ui.graphics.Color? = null,
) {
    val colors = GsTheme.colors
    val (container, content, borderStroke) = when (variant) {
        GsButtonVariant.Primary ->
            Triple(colors.accent, colors.onAccent, null)
        GsButtonVariant.Secondary ->
            Triple(colors.raisedSurface, colors.textPrimary, BorderStroke(1.dp, colors.border))
        GsButtonVariant.Tertiary ->
            Triple(colors.appBackground.copy(alpha = 0f), colors.textSecondary, null)
        GsButtonVariant.Destructive ->
            Triple(colors.error, colors.onError, null)
    }
    val tint = iconTint ?: content
    val interaction = remember { MutableInteractionSource() }
    // The actual icon surface must carry glass, not an opaque raised fill
    // with a reflective border pasted on top. Keep solid semantic variants
    // and the explicit high-contrast fallback.
    val useGlass = variant == GsButtonVariant.Secondary && enabled
    Surface(
        modifier = modifier
            .size(44.dp)
            .then(if (enabled) Modifier.kineticPress(interaction) else Modifier)
            .alpha(if (enabled) 1f else if (com.grapsee.gsai.data.SettingsStore.highContrast) 0.75f else 0.45f)
            .let {
                when {
                    useGlass -> it.gsGlass(GsGlassRole.CompactControl, CircleShape)
                    borderStroke != null && enabled -> it.argentComponentBorder(CircleShape, colors.border)
                    else -> it
                }
            },
        shape = CircleShape,
        color = if (useGlass) androidx.compose.ui.graphics.Color.Transparent else container,
        border = if (enabled) null else borderStroke,
        onClick = onClick,
        enabled = enabled,
        interactionSource = interaction,
    ) {
        androidx.compose.foundation.layout.Box(contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = contentDescription, tint = tint, modifier = Modifier.size(20.dp))
        }
    }
}
