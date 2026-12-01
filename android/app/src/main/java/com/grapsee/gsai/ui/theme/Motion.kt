package com.grapsee.gsai.ui.theme

import android.animation.ValueAnimator
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.grapsee.gsai.data.SettingsStore

/**
 * AERUO KINETIC — motion tokens. Everything moves with intent.
 * Springs over eases; press scales; stagger entrances; aurora only when AI is alive.
 * Radii/spacing delegate to GsRadius/GsSpacing (Tokens.kt). Reduce-motion gates
 * press scale, stagger and decorative clocks. Loading indicators keep a
 * static visible state when motion is reduced.
 */
object GsMotion {
    // Springs (mirror iOS .spring(response:0.35, dampingFraction:0.8))
    fun standard() = spring<Float>(dampingRatio = 0.8f, stiffness = 380f)
    fun snappy() = spring<Float>(dampingRatio = 0.75f, stiffness = Spring.StiffnessMediumLow)
    fun gentle() = spring<Float>(dampingRatio = 0.9f, stiffness = Spring.StiffnessLow)

    const val STAGGER_MS = 30
    const val PRESS_SCALE = 0.97f
    const val CARET_PULSE_MS = 800

    /** Reduce-motion / reduce-animations gate — synced from the Settings store at
     *  the theme root (TheGsAiTheme). When true: kineticPress holds the resting
     *  scale (no press deformation) and GsMotion-driven navigation tweens run at
     *  [REDUCED_TWEEN_MS] instead of their design duration. Continuous
     *  decoration uses the lifecycle-aware gate below. */
    @Volatile
    var reduced: Boolean = false

    const val NAV_TWEEN_MS = 320
    const val REDUCED_TWEEN_MS = 150

    /**
     * Root-level section switches (drawer → Home/Chats/Explore/Create/Library…)
     * get their own, deliberately faster and subtler motion tier than detail
     * pushes ([NAV_TWEEN_MS] directional slide): a short fade with a slight
     * vertical settle — switching product areas must feel instant, not like
     * opening another page. See the motion hierarchy in GsNavHost.
     */
    const val SECTION_TWEEN_MS = 220

    // Radii/spacing — frozen aliases; canonical tokens live in GsRadius/GsSpacing
    // (Tokens.kt). One source of truth for the whole foundation.
    val radiusCard get() = GsRadius.card
    val radiusChip get() = 999.dp
    val radiusSheet get() = GsRadius.sheet
    val radiusInput get() = GsRadius.input

    val spaceXS get() = GsSpacing.xs
    val spaceS get() = GsSpacing.s
    val spaceM get() = GsSpacing.m
    val spaceL get() = GsSpacing.l
    val spaceXL get() = GsSpacing.xl
}

/** One gate for native decorative clocks, including shader and loading
 * surfaces. A static loading state still communicates the operation when
 * reduced motion is enabled. Do not leave clocks alive under an inactive
 * activity or when the platform disables animations. */
@Composable
internal fun rememberGsDecorativeMotionActive(): Boolean {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val resumed = remember(lifecycle) {
        mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED))
    }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, _ ->
            resumed.value = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
        }
        lifecycle.addObserver(observer)
        resumed.value = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
        onDispose { lifecycle.removeObserver(observer) }
    }
    return resumed.value && !SettingsStore.reduceAnimations &&
        !SettingsStore.reduceMotion && ValueAnimator.areAnimatorsEnabled()
}

/**
 * Kinetic press: spring scale-down on press. Use on every tappable surface.
 *
 * The press is detected directly from the pointer stream instead of a shared
 * InteractionSource, so it works under EVERY tap machinery — clickable(),
 * combinedClickable(), Surface(onClick) — without each call site having to
 * thread a source through. It never consumes events, so scrolling still wins:
 * the moment the gesture is consumed (a scroll steals the pointer) the press
 * releases, exactly like a platform state layer.
 *
 * The animated scale is read inside the graphicsLayer block, so a press
 * re-renders only this node's layer — never the composable it decorates.
 * Honors the reduce-motion / reduce-animations settings (reactive — the press
 * spring flattens to no-op the moment either setting is on).
 */
fun Modifier.kineticPress(
    pressedScale: Float = GsMotion.PRESS_SCALE
): Modifier = composed {
    if (SettingsStore.reduceAnimations || SettingsStore.reduceMotion ||
        !ValueAnimator.areAnimatorsEnabled()) {
        this
    } else {
        var pressed by remember { mutableStateOf(false) }
        val scale by animateFloatAsState(
            targetValue = if (pressed) pressedScale else 1f,
            animationSpec = GsMotion.standard(),
            label = "kineticPress"
        )
        this
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    pressed = true
                    try {
                        waitForUpOrCancellation()
                    } finally {
                        pressed = false
                    }
                }
            }
    }
}

/**
 * Kinetic press driven by the component's OWN interaction source. Pass the
 * same [interaction] into the clickable Surface/onClick — the press scale then
 * tracks real touches instead of listening to a source no one emits to.
 * Without this wiring the animation never fires and taps feel dead.
 * Also honors the reduce-motion / reduce-animations settings (reactive).
 */
fun Modifier.kineticPress(
    interaction: MutableInteractionSource,
    pressedScale: Float = GsMotion.PRESS_SCALE
): Modifier = composed {
    val pressed by interaction.collectIsPressedAsState()
    val reduced = SettingsStore.reduceAnimations || SettingsStore.reduceMotion ||
        !ValueAnimator.areAnimatorsEnabled()
    val target = if (reduced) 1f else if (pressed) pressedScale else 1f
    val scale by animateFloatAsState(
        targetValue = target,
        animationSpec = if (reduced) snap() else GsMotion.standard(),
        label = "kineticPress"
    )
    // perf-smooth-4 (cause 10, whole app): this used Modifier.scale(scale) — the
    // animated value read IN COMPOSITION, so every press frame recomposed the
    // decorated node (top bar, mode tiles, drawer rows, settings rows — every
    // component that passes its own interaction source). The same value read
    // inside the graphicsLayer block runs the animation on the render thread:
    // zero recompositions per press, identical pixels.
    this.graphicsLayer {
        val s = scale
        scaleX = s
        scaleY = s
    }
}

/**
 * Aurora brush. STATIC by default — a sliding gradient behind every surface used to
 * recompose each caller every frame (the #1 reported jank source). Pass animated = true
 * only for a true AI-active moment, and prefer Modifier.auroraBackground which animates
 * in the draw phase without recomposing anything.
 */
@Composable
fun rememberAuroraBrush(
    shape: Shape = RoundedCornerShape(GsMotion.radiusCard),
    animated: Boolean = false
): Brush {
    if (!animated || !rememberGsDecorativeMotionActive()) {
        return remember {
            Brush.linearGradient(
                colors = Aeruo.Aurora,
                start = Offset(-100f, 0f),
                end = Offset(500f, 600f)
            )
        }
    }
    val transition = rememberInfiniteTransition(label = "aurora")
    val shift by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 2200, easing = LinearEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "auroraShift"
    )
    val colors = Aeruo.Aurora
    val start = Offset(shift * 400f - 100f, 0f)
    val end = Offset(start.x + 600f, 600f)
    return Brush.linearGradient(colors = colors, start = start, end = end)
}

/**
 * Draw-phase aurora background — the gradient slides while the AI is alive, but the
 * animated state is read inside drawBehind, so nothing ever recomposes; only this node
 * re-renders. Use for the streaming/generating/listening life-signs.
 */
fun Modifier.auroraBackground(shape: Shape): Modifier = composed {
    val active = rememberGsDecorativeMotionActive()
    val colors = Aeruo.Aurora
    if (!active) {
        this.background(remember(colors) {
            Brush.linearGradient(colors, start = Offset(-100f, 0f), end = Offset(500f, 600f))
        }, shape)
    } else {
        val shift = rememberInfiniteTransition(label = "aurora").animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 2200, easing = LinearEasing),
                repeatMode = RepeatMode.Reverse
            ),
            label = "auroraShift"
        )
        this.clip(shape).drawBehind {
            val start = Offset(shift.value * 400f - 100f, 0f)
            drawRect(Brush.linearGradient(colors, start = start, end = Offset(start.x + 600f, 600f)))
        }
    }
}

/** Staggered entrance delay for list items. */
fun staggerDelay(index: Int): Int = if (GsMotion.reduced) 0 else index * GsMotion.STAGGER_MS

/** Placeholder pulser for skeletons. Reduce motion holds the mid-alpha frame —
 *  a loading placeholder is decoration, not an AI life-sign, so it flattens
 *  like every other gated loop. */
@Composable
private fun rememberSkeletonAlpha(): State<Float> =
    if (!rememberGsDecorativeMotionActive()) {
        remember { mutableStateOf(0.65f) }
    } else {
        rememberInfiniteTransition(label = "skeleton").animateFloat(
            initialValue = 0.45f,
            targetValue = 0.9f,
            animationSpec = infiniteRepeatable(tween(700), RepeatMode.Reverse),
            label = "skeletonAlpha"
        )
    }

@Composable
fun skeletonAlpha(): Float = rememberSkeletonAlpha().value

/** The animation is read during drawing, not composition of the list row. */
@Composable
fun Modifier.skeletonSurface(shape: Shape, color: Color): Modifier = composed {
    val alpha = rememberSkeletonAlpha()
    this.clip(shape).drawBehind { drawRect(color.copy(alpha = alpha.value)) }
}

/** Soft elevation shadow (editorial, subtle). */
fun Modifier.softElevation(elevation: Dp = 2.dp): Modifier = this
