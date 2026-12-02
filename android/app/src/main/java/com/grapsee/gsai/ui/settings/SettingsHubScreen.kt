package com.grapsee.gsai.ui.settings

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.grapsee.gsai.data.AccountStore
import com.grapsee.gsai.data.SettingsStore
import com.grapsee.gsai.ui.theme.LocalGsIsDark
import com.grapsee.gsai.ui.theme.kineticPress
import com.grapsee.gsai.ui.components.gsGlass
import com.grapsee.gsai.ui.components.GsGlassRole
import com.grapsee.gsai.ui.components.GsMetallicBadge
import com.grapsee.gsai.ui.components.GsWellTone
import com.grapsee.gsai.ui.components.LOTUS_BLEED_ALPHA
import com.grapsee.gsai.ui.components.RefAvatar
import com.grapsee.gsai.ui.components.RefCard
import com.grapsee.gsai.ui.components.RefGroupHeader
import com.grapsee.gsai.ui.components.RefInlinePill
import com.grapsee.gsai.ui.components.RefNavRow
import com.grapsee.gsai.ui.components.RefRowDivider
import com.grapsee.gsai.ui.components.RefSettingsPage
import com.grapsee.gsai.ui.components.RefWellTile
import com.grapsee.gsai.ui.icons.GsIcons
import com.grapsee.gsai.ui.navigation.GsRoutes
import com.grapsee.gsai.ui.theme.GsFonts
import com.grapsee.gsai.ui.theme.GsTheme

/**
 * SETTINGS HUB — rebuilt to the committed reference
 * (docs/reference/settings/settings-hub.png, geometry in
 * shared-contracts' sibling docs/reference/settings/settings-geometry.json).
 *
 * The mock's shape: identity card with the blossom bleed, the Upgrade card,
 * three captioned groups of destination rows (one glass card each, hairline
 * separators), and the standalone Log Out card. Every row keeps a real
 * destination. Language used to borrow Appearance because it had no page; it
 * has one now (SETTINGS_LANGUAGE), and the row goes there.
 */
@Composable
fun SettingsHubScreen(
    onBack: () -> Unit,
    onNavigate: (String) -> Unit,
    onLocalAiRequested: () -> Unit = {},
    onLogout: () -> Unit = {},
) {
    val context = LocalContext.current
    val colors = GsTheme.colors
    val name = AccountStore.displayName(context)
    val email = AccountStore.email(context)
    val initials = initialsOf(name).ifBlank { "GS" }

    RefSettingsPage(
        title = "Settings",
        subtitle = "Customize your Nexly experience",
        onBack = onBack,
    ) {
        // ---- Identity card ------------------------------------------------
        RefCard(role = GsGlassRole.CardLight) {
            Box(Modifier.fillMaxWidth()) {
                // The mock's blossom bleed: the shipped lotus photograph, faded
                // into the card's right edge (no new raster minted).
                //
                // `matchParentSize`, not `fillMaxHeight`: a 190dp-wide lotus is
                // 89.8dp tall at its own aspect, and `fillMaxHeight` does nothing
                // against the unbounded height a Column hands its child — so the
                // image was sizing THIS CARD (114.4pt against the mock's ~78) and
                // the fade overlay below measured zero height and never painted.
                Image(
                    painter = painterResource(com.grapsee.gsai.R.drawable.gs_home_lotus_new),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .matchParentSize()
                        .alpha(if (SettingsStore.highContrast || SettingsStore.backgroundStyle == "Solid") 0f
                            else if (LocalGsIsDark.current) LOTUS_BLEED_ALPHA * 0.25f else LOTUS_BLEED_ALPHA),
                )
                Box(
                    Modifier
                        .matchParentSize()
                        .background(
                            Brush.horizontalGradient(
                                0f to colors.glassSurface,
                                0.45f to colors.glassSurface.copy(alpha = 0.55f),
                                1f to Color.Transparent,
                            )
                        ),
                )
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .kineticPress()
                        .clickable(
                            role = Role.Button,
                            onClickLabel = "Profile and preferences",
                        ) { onNavigate(GsRoutes.PROFILE) }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box {
                        RefAvatar(initials = initials, size = 52.dp)
                        // The mock's edit badge, bottom-right of the avatar.
                        Box(
                            Modifier
                                .align(Alignment.BottomEnd)
                                .offset(x = 3.dp, y = 3.dp)
                                .size(26.dp)
                                .gsGlass(GsGlassRole.CompactControl, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                GsIcons.PenLine,
                                contentDescription = null,
                                tint = colors.textPrimary,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                    Spacer(Modifier.width(11.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            name.ifBlank { "Your account" },
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            fontFamily = GsFonts.Product,
                            color = colors.textPrimary,
                        )
                        Text(
                            email.ifBlank { "No Grapsee address on this device" },
                            fontSize = 11.sp,
                            fontFamily = GsFonts.Product,
                            color = colors.textTertiary,
                        )
                        Spacer(Modifier.height(3.dp))
                        Box(
                            Modifier
                                .gsGlass(GsGlassRole.InlineLabel, RoundedCornerShape(999.dp))
                                .padding(horizontal = 9.dp, vertical = 4.dp),
                        ) {
                            Text(
                                com.grapsee.gsai.data.PlanStore.planName,
                                fontSize = 10.5.sp,
                                fontWeight = FontWeight.Medium,
                                fontFamily = GsFonts.Product,
                                color = colors.textPrimary,
                            )
                        }
                    }
                    Spacer(Modifier.width(6.dp))
                    Icon(
                        GsIcons.ChevronRight,
                        contentDescription = null,
                        tint = colors.textSecondary,
                        modifier = Modifier.size(19.dp),
                    )
                }
            }
        }

        // ---- Upgrade card -------------------------------------------------
        Spacer(Modifier.height(10.dp))
        RefCard(role = GsGlassRole.CardLight) {
            BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp)) {
            val compact = maxWidth < 320.dp * LocalDensity.current.fontScale.coerceAtLeast(1f)
            val planAction: @Composable () -> Unit = {
                RefInlinePill(label = "View plan", icon = GsIcons.ArrowRight) {
                    onNavigate(GsRoutes.SETTINGS_PLAN)
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                RefWellTile(icon = GsIcons.Sparkles, tone = GsWellTone.Peach, size = 34.dp)
                Spacer(Modifier.width(11.dp))
                Column(Modifier.weight(1f)) {
                    val label: @Composable () -> Unit = {
                        Text("Upgrade to Nexly Pro", fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold, fontFamily = GsFonts.Product,
                            color = colors.textPrimary)
                    }
                    if (compact) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            label()
                            GsMetallicBadge("PRO")
                        }
                    } else {
                        Row(verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            Box(Modifier.weight(1f, fill = false)) { label() }
                            GsMetallicBadge("PRO")
                        }
                    }
                    Spacer(Modifier.height(2.dp))
                    Text(
                        "Get more power, faster responses, and exclusive features.",
                        fontSize = 10.5.sp,
                        lineHeight = 15.sp,
                        fontFamily = GsFonts.Product,
                        color = colors.textTertiary,
                    )
                    if (compact) {
                        Spacer(Modifier.height(6.dp))
                        planAction()
                    }
                }
                if (!compact) {
                    Spacer(Modifier.width(8.dp))
                    planAction()
                }
            }
            }
        }

        // ---- Personalization ---------------------------------------------
        RefGroupHeader("Personalization", "Make Nexly feel like you")
        RefCard(role = GsGlassRole.CardLight) {
            RefNavRow(
                title = "Profile & Preferences",
                subtitle = "Your name, interests and style",
                onClick = { onNavigate(GsRoutes.PROFILE) },
                leading = { RefWellTile(GsIcons.UserRound, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Memory",
                subtitle = "Let Nexly remember what matters",
                onClick = { onNavigate(GsRoutes.SETTINGS_MEMORY) },
                leading = { RefWellTile(GsIcons.Brain, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Appearance",
                subtitle = "Theme, accent color, and display",
                onClick = { onNavigate(GsRoutes.SETTINGS_APPEARANCE) },
                leading = { RefWellTile(GsIcons.Palette, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Language",
                subtitle = "Choose your preferred language",
                onClick = { onNavigate(GsRoutes.SETTINGS_LANGUAGE) },
                leading = { RefWellTile(GsIcons.Globe, GsWellTone.Peach, 28.dp) },
            )
        }

        // ---- Privacy & Data ----------------------------------------------
        RefGroupHeader("Privacy & Data", "Your data, your control")
        RefCard(role = GsGlassRole.CardLight) {
            RefNavRow(
                title = "Privacy Settings",
                subtitle = "Manage your data and activity",
                onClick = { onNavigate(GsRoutes.SETTINGS_PRIVACY) },
                leading = { RefWellTile(GsIcons.Lock, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            // "Data Controls" used to sit here pointing at the same page as the
            // row above it. The page it named is the Privacy page — titled
            // "Privacy & Data Controls" — so the alias is gone and the slot now
            // holds a destination that did not exist on this hub at all.
            RefNavRow(
                title = "Connected Apps",
                subtitle = "Integrations and permissions",
                onClick = { onNavigate(GsRoutes.SETTINGS_INTEGRATIONS) },
                leading = { RefWellTile(GsIcons.Paperclip, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            // This row used to open the Privacy page — the same destination as
            // the two rows above it, under a label that promises export and
            // deletion. The Data page is the one that actually owns both, so
            // the row now goes where its name says.
            RefNavRow(
                title = "Export / Delete Data",
                subtitle = "Download or remove your data",
                onClick = { onNavigate(GsRoutes.SETTINGS_DATA) },
                leading = { RefWellTile(GsIcons.Database, GsWellTone.Peach, 28.dp) },
            )

        }

        // ---- App Settings -------------------------------------------------
        RefGroupHeader("App Settings", "Fine-tune your experience")
        RefCard(role = GsGlassRole.CardLight) {
            // GsRoutes.SETTINGS_AI has been registered in GsNavHost since the
            // reference screens landed, but NOTHING navigated to it: the model /
            // reasoning screen the reference set includes was unreachable, which is
            // why the capture suite could never photograph it. The row lives in the
            // last group so every card the settings pixel gate anchors on (profile,
            // Personalization, Privacy) keeps its measured y.
            RefNavRow(
                title = "AI Intelligence",
                subtitle = "Model, reasoning effort and preferences",
                onClick = { onNavigate(GsRoutes.SETTINGS_AI) },
                leading = { RefWellTile(GsIcons.Sparkles, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Notifications",
                subtitle = "Stay updated with important alerts",
                onClick = { onNavigate(GsRoutes.SETTINGS_NOTIFICATIONS) },
                leading = { RefWellTile(GsIcons.Bell, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Device & Account",
                subtitle = "Manage your devices and sessions",
                onClick = { onNavigate(GsRoutes.SETTINGS_ACCOUNT) },
                leading = { RefWellTile(GsIcons.Smartphone, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            // Three more registered-but-unreachable destinations, the same
            // defect the AI Intelligence row above exists for: Chat &
            // Conversations, Voice & Speech and Accessibility had screens and
            // routes but no way in. They join the last group for the same
            // reason — no card the pixel gate anchors on moves.
            RefNavRow(
                title = "Chat & Conversations",
                subtitle = "How new chats behave",
                onClick = { onNavigate(GsRoutes.SETTINGS_CHAT) },
                leading = { RefWellTile(GsIcons.MessageCircle, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Voice & Speech",
                subtitle = "Listen, speak and keep your hands free",
                onClick = { onNavigate(GsRoutes.SETTINGS_VOICE) },
                leading = { RefWellTile(GsIcons.Mic, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "Accessibility",
                subtitle = "Contrast, text size and motion",
                onClick = { onNavigate(GsRoutes.SETTINGS_ACCESSIBILITY) },
                leading = { RefWellTile(GsIcons.Eye, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            // Help & Support was registered as a route with nothing pointing at
            // it — the same unreachable-screen bug this file's AI Intelligence
            // row exists to fix. It sits in the last group for the same reason:
            // every card the settings pixel gate anchors on stays put.
            RefNavRow(
                title = "Help & Support",
                subtitle = "FAQs, troubleshooting and contact",
                onClick = { onNavigate(GsRoutes.SETTINGS_HELP) },
                leading = { RefWellTile(GsIcons.CircleHelp, GsWellTone.Peach, 28.dp) },
            )
            RefRowDivider()
            RefNavRow(
                title = "About Nexly",
                subtitle = "Version, terms and support",
                onClick = { onNavigate(GsRoutes.SETTINGS_ABOUT) },
                leading = { RefWellTile(GsIcons.Info, GsWellTone.Peach, 28.dp) },
            )
        }

        // ---- Log Out ------------------------------------------------------
        Spacer(Modifier.height(10.dp))
        RefCard(role = GsGlassRole.CardLight) {
            RefNavRow(
                title = "Log Out",
                subtitle = "Sign out from your account",
                onClick = onLogout,
                leading = { RefWellTile(GsIcons.LogOut, GsWellTone.Peach, 28.dp) },
            )
        }
        Spacer(Modifier.height(14.dp))
    }
}

internal fun initialsOf(name: String): String {
    val parts = name.trim().split(Regex("\\s+")).filter { it.isNotBlank() }
    return when {
        parts.isEmpty() -> "GS"
        parts.size == 1 -> parts.first().take(2).uppercase()
        else -> (parts.first().take(1) + parts.last().take(1)).uppercase()
    }
}
