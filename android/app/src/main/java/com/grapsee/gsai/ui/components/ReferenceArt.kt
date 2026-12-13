package com.grapsee.gsai.ui.components

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.R

enum class RefArt(val resource: Int) {
    Companion(R.drawable.gs_companion_orb),
    Travel(R.drawable.gs_travel_agent_orb),
    Bloom(R.drawable.gs_art_bloom),
    Conversation(R.drawable.gs_art_conversation),
    Search(R.drawable.gs_art_search),
    Offline(R.drawable.gs_art_offline),
    Error(R.drawable.gs_art_error),
    Library(R.drawable.gs_art_library),
    Voice(R.drawable.gs_art_voice),
    Success(R.drawable.gs_art_success),
    Privacy(R.drawable.gs_art_privacy),
    Archive(R.drawable.gs_art_archive),
    Notifications(R.drawable.gs_art_notifications),
    Video(R.drawable.gs_art_video),
    Clarity(R.drawable.gs_art_clarity),
    Reflection(R.drawable.gs_art_reflection),
    Pearl(R.drawable.gs_art_pearl),
    Lotus(R.drawable.gs_art_lotus),
}

@Composable
fun RefArtwork(
    art: RefArt,
    modifier: Modifier = Modifier,
    size: Dp = 120.dp,
    contentDescription: String = "GS illustration",
) {
    Image(
        painter = painterResource(sceneResource(art.resource)),
        contentDescription = contentDescription.takeIf { it.isNotBlank() },
        modifier = modifier.size(size)
    )
}
