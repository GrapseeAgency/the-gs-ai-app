package com.grapsee.gsai.ui.components

import com.grapsee.gsai.R
import com.grapsee.gsai.ui.theme.LocalGsIsDark
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import com.grapsee.gsai.data.SettingsStore

/**
 * A deliberately restrained idle motion: a configurable breath, drift, and lift.
 * It gives the artwork life without turning a frequently visited screen into
 * a loading indicator. SettingsStore gates both animations and accessibility.
 */
@Composable
fun AnimatedGsIllustration(
    @DrawableRes resourceId: Int,
    contentDescription: String?,
    size: Dp,
    modifier: Modifier = Modifier,
    shape: Shape? = null,
    breathDuration: Int = 2400,
    rotationDegrees: Float = 2.2f,
    liftPixels: Float = -3f,
    startDelayMillis: Int = 0,
) {
    val reduced = SettingsStore.reduceMotion || SettingsStore.reduceAnimations
    val transition = rememberInfiniteTransition(label = "gs-illustration-motion")
    val breath by transition.animateFloat(
        initialValue = 1f,
        targetValue = if (reduced) 1f else 1.035f,
        animationSpec = infiniteRepeatable(
            animation = tween(breathDuration, delayMillis = startDelayMillis, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "gs-illustration-breath"
    )
    val drift by transition.animateFloat(
        initialValue = 0f,
        targetValue = if (reduced) 0f else rotationDegrees,
        animationSpec = infiniteRepeatable(
            animation = tween(3200, delayMillis = startDelayMillis, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "gs-illustration-drift"
    )
    val lift by transition.animateFloat(
        initialValue = 0f,
        targetValue = if (reduced) 0f else liftPixels,
        animationSpec = infiniteRepeatable(
            animation = tween(2800, delayMillis = startDelayMillis, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "gs-illustration-lift"
    )
    Image(
        painter = painterResource(resourceId),
        contentDescription = contentDescription,
        modifier = modifier
            .size(size)
            .then(if (shape != null) Modifier.clip(shape) else Modifier)
            .graphicsLayer {
                scaleX = breath
                scaleY = breath
                rotationZ = drift
                translationY = lift
            }
    )
}

@Composable
@DrawableRes
internal fun sceneResource(@DrawableRes day: Int): Int {
    if (!LocalGsIsDark.current) return day
    return when (day) {
        R.drawable.gs_companion_orb -> R.drawable.gs_companion_orb_night
        R.drawable.gs_home_avatar -> R.drawable.gs_home_avatar_night
        R.drawable.gs_home_mind_orb -> R.drawable.gs_home_mind_orb_night
        R.drawable.gs_travel_agent_orb -> R.drawable.gs_travel_agent_orb_night
        R.drawable.gs_home_backdrop -> R.drawable.gs_home_backdrop_night
        R.drawable.gs_explore_backdrop -> R.drawable.gs_explore_backdrop_night
        R.drawable.gs_discover_hero -> R.drawable.gs_discover_hero_night
        R.drawable.gs_explore_col_design -> R.drawable.gs_explore_col_design_night
        R.drawable.gs_explore_col_learning -> R.drawable.gs_explore_col_learning_night
        R.drawable.gs_explore_col_work -> R.drawable.gs_explore_col_work_night
        R.drawable.gs_explore_hero -> R.drawable.gs_explore_hero_night
        R.drawable.gs_explore_kyoto -> R.drawable.gs_explore_kyoto_night
        R.drawable.gs_home_lotus_new -> R.drawable.gs_home_lotus_new_night
        R.drawable.gs_home_video_art -> R.drawable.gs_home_video_art_night
        R.drawable.gs_art_bloom -> R.drawable.gs_art_bloom_night
        R.drawable.gs_art_conversation -> R.drawable.gs_art_conversation_night
        R.drawable.gs_art_search -> R.drawable.gs_art_search_night
        R.drawable.gs_art_offline -> R.drawable.gs_art_offline_night
        R.drawable.gs_art_error -> R.drawable.gs_art_error_night
        R.drawable.gs_art_library -> R.drawable.gs_art_library_night
        R.drawable.gs_art_voice -> R.drawable.gs_art_voice_night
        R.drawable.gs_art_success -> R.drawable.gs_art_success_night
        R.drawable.gs_art_privacy -> R.drawable.gs_art_privacy_night
        R.drawable.gs_art_archive -> R.drawable.gs_art_archive_night
        R.drawable.gs_art_notifications -> R.drawable.gs_art_notifications_night
        R.drawable.gs_art_video -> R.drawable.gs_art_video_night
        R.drawable.gs_art_clarity -> R.drawable.gs_art_clarity_night
        R.drawable.gs_art_reflection -> R.drawable.gs_art_reflection_night
        R.drawable.gs_art_pearl -> R.drawable.gs_art_pearl_night
        R.drawable.gs_art_lotus -> R.drawable.gs_art_lotus_night
        else -> day
    }
}
