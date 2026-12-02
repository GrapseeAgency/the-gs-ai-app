package com.grapsee.gsai.ui.theme

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.Window
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import com.grapsee.gsai.data.SettingsStore

/**
 * Accessibility wiring composition locals — provided at the theme root from
 * [SettingsStore] (snapshot state, so a Settings flip recomposes this root and
 * re-provides live). Consumed inside the shared component layer only — no
 * call sites change.
 */

/** Settings → "Screen reader hints": adds factual TalkBack hints on actionable
 *  shared components. No visuals — TalkBack reads the hints; sighted UI is
 *  byte-identical. (Component-layer alias: LocalGsScreenReaderHints.) */
val LocalScreenReaderHints = staticCompositionLocalOf { false }

/** Settings → "High contrast": the semantic GsColors constructors take the
 *  flag directly (stronger text/border raw values); this local additionally
 *  lets component-layer code react (e.g. heavier dividers). */
val LocalHighContrast = staticCompositionLocalOf { false }

/** The APP-resolved appearance (Light/Dark/System themeMode already applied) —
 *  ink-mirroring custom drawing like the Phase 4 activity orb needs the app's
 *  dark flag, not the OS one (a forced-light app on a dark system must draw
 *  dark ink). */
val LocalGsIsDark = staticCompositionLocalOf { false }

/**
 * AERUO KINETIC theme root.
 *
 * Beyond the color scheme this is where the appearance + accessibility
 * Settings are actually wired into the app:
 *  - themeMode: Light / Dark / System resolves the app appearance (live);
 *  - highContrast: semantic GsColors built with high-contrast raw values;
 *  - fontScale: multiplies the system font scale for the whole tree via
 *    LocalDensity, so every sp-sized text in the app truly rescales (the
 *    semantic GsTextSet code/metadata/button roles use the same density);
 *  - haptics: publishes the global GsHaptics gate;
 *  - reduceAnimations + reduceMotion: publishes GsMotion.reduced;
 *  - screenReaderHints + highContrast: provided as composition locals;
 *  - system bars' icon appearance follows the APP theme, not the OS theme.
 * All inputs read snapshot state, so a Settings change recomposes this root.
 */
@Composable
fun TheGsAiTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    val dark = when (SettingsStore.themeMode) {
        "Light" -> false
        "Dark" -> true
        else -> darkTheme
    }
    val highContrast = SettingsStore.highContrast
    val fontScale = SettingsStore.fontScale.takeIf { it.isFinite() }?.coerceIn(0.85f, 1.30f) ?: 1f

    val gsColors = if (dark) {
        darkGsColors(highContrast, SettingsStore.accentId)
    } else {
        lightGsColors(highContrast, SettingsStore.accentId)
    }
    // TextStyle sizes are sp and already resolve through LocalDensity.
    // Pre-scaling them as well would multiply the app preference twice.
    val textSet = remember { gsTextSet(1f) }

    // Settings → platform gates (see GsHaptics.kt / Motion.kt).
    SyncHapticsGate()
    GsMotion.reduced = SettingsStore.reduceAnimations || SettingsStore.reduceMotion

    val baseDensity = LocalDensity.current
    val effectiveScale = if (baseDensity.fontScale > 1f)
        maxOf(baseDensity.fontScale, baseDensity.fontScale * fontScale)
    else baseDensity.fontScale * fontScale
    // Retain the platform density implementation (including nonlinear font
    // scaling) when the app's preference does not alter the system scale.
    val scaledDensity = if (effectiveScale == baseDensity.fontScale) baseDensity
        else Density(density = baseDensity.density, fontScale = effectiveScale)

    // System bars follow the APP theme, not the OS theme — otherwise a
    // forced-light app on a dark system renders unreadable status icons.
    val view = LocalView.current
    SideEffect {
        val window = view.context.findWindow()
        if (window != null) {
            WindowCompat.getInsetsController(window, view).isAppearanceLightStatusBars = !dark
            WindowCompat.getInsetsController(window, view).isAppearanceLightNavigationBars = !dark
        }
    }

    CompositionLocalProvider(
        LocalDensity provides scaledDensity,
        LocalGsColors provides gsColors,
        LocalGsTextSet provides textSet,
        LocalScreenReaderHints provides SettingsStore.screenReaderHints,
        LocalHighContrast provides highContrast,
        LocalGsIsDark provides dark,
        com.grapsee.gsai.ui.components.LocalGsScreenReaderHints provides SettingsStore.screenReaderHints,
    ) {
        MaterialTheme(
            colorScheme = gsColors.toMaterialScheme(dark),
            typography = GsTypography, // font scale flows through LocalDensity
        ) {
            // THE APP PAINTS ITS OWN GROUND, ONCE.
            //
            // Full-bleed pages that draw their own artwork (the pre-chat hero,
            // the model picker) simply did not fill a background, so in dark mode
            // they inherited whatever was behind them — and every text token in
            // dark is near-white. The result was white type on a white page:
            // titles, model names, placeholders and row labels were literally
            // invisible. Fixing that screen by screen is how it stayed broken;
            // the window canvas belongs to the theme, not to each page's memory.
            androidx.compose.foundation.layout.Box(
                modifier = androidx.compose.ui.Modifier
                    .fillMaxSize()
                    .background(gsColors.appBackground)
            ) {
                content()
            }
        }
    }
}

private fun Context.findWindow(): Window? = when (this) {
    is Activity -> window
    is ContextWrapper -> baseContext.findWindow()
    else -> null
}

/** Non-Material text roles (code / metadata / button), scaled by fontScale. */
fun gsTextSet(fontScale: Float): GsTextSet {
    val code = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Normal,
        fontSize = 13.sp,
        lineHeight = 20.sp,
    )
    val codeBlock = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 22.sp,
    )
    val metadata = TextStyle(
        fontFamily = GsFonts.Product,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 14.sp,
        letterSpacing = 0.3.sp,
    )
    val button = TextStyle(
        fontFamily = GsFonts.Product,
        fontWeight = FontWeight.Medium,
        fontSize = 14.sp,
        lineHeight = 19.sp,
        letterSpacing = 0.2.sp,
    )
    if (fontScale == 1.0f) return GsTextSet(code, codeBlock, metadata, button)
    fun TextStyle.scaled(): TextStyle = copy(
        fontSize = (fontSize.value * fontScale).sp,
        lineHeight = (lineHeight.value * fontScale).sp,
    )
    return GsTextSet(code.scaled(), codeBlock.scaled(), metadata.scaled(), button.scaled())
}
