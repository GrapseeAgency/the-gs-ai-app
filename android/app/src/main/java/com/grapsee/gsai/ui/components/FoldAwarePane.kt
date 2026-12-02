package com.grapsee.gsai.ui.components

import android.app.Activity
import android.graphics.Rect
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.union
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import kotlin.math.roundToInt

// Physical exclusion margins from the activity window, also inherited by
// separate full-window Compose dialogs. They must not center over a hinge.
private data class FoldPaneMargins(val left: Int = 0, val top: Int = 0, val right: Int = 0, val bottom: Int = 0) {
    val active: Boolean get() = left > 0 || top > 0 || right > 0 || bottom > 0
    fun insets() = WindowInsets(left, top, right, bottom)
}
private val LocalFoldPaneMargins = staticCompositionLocalOf { FoldPaneMargins() }

@Composable
internal fun gsFullWindowSafeInsets(): WindowInsets =
    WindowInsets.safeDrawing.union(LocalFoldPaneMargins.current.insets())

@Composable
internal fun gsHasSeparatedPane(): Boolean = LocalFoldPaneMargins.current.active

/**
 * Keep the existing single-pane workspace usable on separating hinges.
 * Window size alone cannot express a physical gap in an unfolded display.
 * This is deliberately a safe single-pane fallback, not a second navigation
 * graph or a claim of a fully optimized two-pane experience.
 */
@Composable
internal fun FoldAwarePane(activity: Activity, content: @Composable () -> Unit) {
    val features = remember(activity) {
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity)
            .map { info ->
                info.displayFeatures.filterIsInstance<FoldingFeature>()
                    .filter { it.isSeparating || it.occlusionType == FoldingFeature.OcclusionType.FULL }
            }
            .catch { emit(emptyList()) }
    }
    val folds by features.collectAsStateWithLifecycle(initialValue = emptyList())
    var origin by remember { mutableStateOf(Offset.Zero) }
    BoxWithConstraints(
        Modifier.fillMaxSize().onGloballyPositioned { coordinates ->
            val next = coordinates.positionInWindow()
            if (next.x.isFinite() && next.y.isFinite() && next != origin) origin = next
        }
    ) {
        val density = LocalDensity.current
        val width = with(density) { maxWidth.roundToPx() }
        val height = with(density) { maxHeight.roundToPx() }
        // A tabletop fold can leave the physically larger pane completely
        // behind the IME. Choose by usable area, not raw display area.
        val usableBounds = if (folds.isEmpty()) Rect(0, 0, width, height) else {
            val insets = WindowInsets.safeDrawing
            val direction = LocalLayoutDirection.current
            val safeLeft = insets.getLeft(density, direction).coerceIn(0, width)
            val safeTop = insets.getTop(density).coerceIn(0, height)
            Rect(safeLeft, safeTop,
                (width - insets.getRight(density, direction)).coerceIn(safeLeft, width),
                (height - insets.getBottom(density)).coerceIn(safeTop, height))
        }
        val pane = remember(folds, width, height, origin, usableBounds) {
            largestUnobstructedPane(width, height, origin, folds, usableBounds)
        }
        val left = pane.left
        val top = pane.top
        val right = width - pane.right
        val bottom = height - pane.bottom
        Box(
            Modifier.fillMaxSize()
                .absolutePadding(
                    left = with(density) { left.toDp() },
                    top = with(density) { top.toDp() },
                    right = with(density) { right.toDp() },
                    bottom = with(density) { bottom.toDp() }
                )
                // Already removed window space must not be charged a second
                // time by descendants applying system-bar or IME insets.
                .consumeWindowInsets(WindowInsets(left, top, right, bottom))
        ) {
            CompositionLocalProvider(LocalFoldPaneMargins provides FoldPaneMargins(left, top, right, bottom)) {
                content()
            }
        }
    }
}

private fun largestUnobstructedPane(
    width: Int,
    height: Int,
    origin: Offset,
    folds: List<FoldingFeature>,
    usableBounds: Rect,
): Rect {
    val full = Rect(0, 0, width.coerceAtLeast(0), height.coerceAtLeast(0))
    if (width <= 0 || height <= 0 || folds.isEmpty()) return full
    var candidates = listOf(full)
    for (fold in folds) {
        val gap = Rect(fold.bounds).apply {
            offset(-origin.x.roundToInt(), -origin.y.roundToInt())
        }
        candidates = candidates.flatMap { pane ->
            val vertical = fold.orientation == FoldingFeature.Orientation.VERTICAL
            // Ignore features outside the current pane. A fold can have zero
            // thickness, so do not use Rect.intersects for the split itself.
            val crosses = if (vertical) {
                gap.left < pane.right && gap.right > pane.left &&
                    gap.bottom > pane.top && gap.top < pane.bottom
            } else {
                gap.top < pane.bottom && gap.bottom > pane.top &&
                    gap.right > pane.left && gap.left < pane.right
            }
            // Features can straddle a window edge after a resize. Clamp the
            // cut to that window rather than silently placing controls on it.
            if (!crosses) listOf(pane)
            else if (vertical) listOf(
                Rect(pane.left, pane.top, gap.left.coerceIn(pane.left, pane.right), pane.bottom),
                Rect(gap.right.coerceIn(pane.left, pane.right), pane.top, pane.right, pane.bottom)
            ).filter { it.width() > 0 && it.height() > 0 }
            else listOf(
                Rect(pane.left, pane.top, pane.right, gap.top.coerceIn(pane.top, pane.bottom)),
                Rect(pane.left, gap.bottom.coerceIn(pane.top, pane.bottom), pane.right, pane.bottom)
            ).filter { it.width() > 0 && it.height() > 0 }
        }
    }
    return candidates.maxWithOrNull(
        compareBy<Rect> { pane ->
            val visibleWidth = (minOf(pane.right, usableBounds.right) -
                maxOf(pane.left, usableBounds.left)).coerceAtLeast(0)
            val visibleHeight = (minOf(pane.bottom, usableBounds.bottom) -
                maxOf(pane.top, usableBounds.top)).coerceAtLeast(0)
            visibleWidth.toLong() * visibleHeight
        }.thenBy { it.width().toLong() * it.height() }
    ) ?: full
}
