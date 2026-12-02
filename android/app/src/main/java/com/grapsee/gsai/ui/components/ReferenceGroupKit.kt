package com.grapsee.gsai.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import com.grapsee.gsai.ui.theme.kineticPress
import com.grapsee.gsai.data.SettingsStore
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.layout.ContentScale
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.grapsee.gsai.ui.theme.GsFonts
import com.grapsee.gsai.ui.theme.GsTheme
import com.grapsee.gsai.ui.theme.LocalGsIsDark

/**
 * REFERENCE GROUP KIT — the Settings pages' shared primitives, measured from
 * the committed mocks (docs/reference/settings/settings-geometry.json):
 *
 *   card inset 21.8pt (0.0554 W) · wells 28pt pastel circles · rows 48dp-ish
 *   pitch with 50pt-indented hairlines · section title 17 + right caption 12
 *   · compact peach pills.
 *
 * Additive on purpose: RefRow / RefIconTile / RefSectionLabel / RefDivider /
 * RefPrimaryButton stay EXACTLY as they are, because ~15 screens compose them
 * and no mock asks those screens to move. The settings screens compose this
 * kit instead (the plan's "one kit per platform" rule).
 */

/**
 * How much of the shipped lotus photograph the identity card shows.
 *
 * The mock's blossom corner measures R-B 33.5 and a 9.6 L spread; the raw
 * photograph in the same corner measures 44.1 and 18.9 — twice the contrast and
 * further into magenta. Drawn at 45% over the card's pearl fill both numbers
 * land within a couple of L of the mock, which is what makes it read as the
 * reference's pale impression instead of a flower pasted onto a settings page.
 * iOS mirrors the same number (`GsSettingsKit`), so the two platforms bleed
 * identically.
 */
const val LOTUS_BLEED_ALPHA = 0.45f

/** The mocks' pastel wells: a pale wash and the ink drawn on it. */
enum class GsWellTone(val wash: Color, val ink: Color) {
    Peach(Color(0xFFFDE8DA), Color(0xFFB85C12)),
    Rose(Color(0xFFFBE0E6), Color(0xFFC43366)),
    Lilac(Color(0xFFEDE9FE), Color(0xFF5A50D6)),
    Blue(Color(0xFFDDEBFC), Color(0xFF1663C4)),
    Mint(Color(0xFFDDF3E6), Color(0xFF177A50)),
}

/** Passive icon wells share a tonal, translucent finish. In dark mode the
 * old opaque pastel fill made each small icon look like a white sticker. */
@Composable
internal fun gsTonalWellInk(tone: GsWellTone): Color = when {
    SettingsStore.highContrast -> GsTheme.colors.textPrimary
    LocalGsIsDark.current -> tone.wash
    else -> tone.ink
}

@Composable
internal fun Modifier.gsTonalWell(tone: GsWellTone, shape: Shape): Modifier {
    val dark = LocalGsIsDark.current
    val highContrast = SettingsStore.highContrast
    val colors = GsTheme.colors
    val top = when {
        highContrast -> colors.raisedSurface
        dark -> tone.ink.copy(alpha = 0.30f)
        else -> Color.White.copy(alpha = 0.70f)
    }
    val bottom = when {
        highContrast -> colors.raisedSurface
        dark -> tone.wash.copy(alpha = 0.12f)
        else -> tone.wash.copy(alpha = 0.88f)
    }
    val rim = if (highContrast) colors.textPrimary else Color.White
    return then(if (highContrast) Modifier else Modifier.shadow(2.dp, shape,
        ambientColor = tone.ink.copy(alpha = 0.08f), spotColor = tone.ink.copy(alpha = 0.12f)))
        .background(Brush.verticalGradient(listOf(top, bottom)), shape)
        .border(1.dp, Brush.verticalGradient(listOf(
            rim.copy(alpha = if (highContrast) 0.85f else if (dark) 0.36f else 0.95f),
            rim.copy(alpha = if (highContrast) 0.85f else if (dark) 0.12f else 0.45f),
        )), shape)
}

/** Section title with the mock's right-aligned whisper caption, and an
 *  optional real link ("View all") after it. The null path emits exactly the
 *  layout every existing screen already uses.
 *
 *  The type sizes are the six new sheets' own, measured off their ink at
 *  1.644 px/pt (393pt canvas): "Notification Types" inks 105.2pt wide, which
 *  is Inter Tight Semibold 13.0 (advance 106.0); "Choose what to receive" inks
 *  85.8pt = 8.5pt. The earlier 11.5/9.5 was the settings hub's scale, and it
 *  made every group header on these sheets 12% small. */
@Composable
fun RefGroupHeader(
    title: String,
    caption: String? = null,
    modifier: Modifier = Modifier,
    leadingIcon: ImageVector? = null,
    onCaptionClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val colors = GsTheme.colors
    BoxWithConstraints(modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp)) {
        val compact = maxWidth < 340.dp || LocalDensity.current.fontScale > 1.2f
        val headingContent: @Composable () -> Unit = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (leadingIcon != null) {
                    Icon(leadingIcon, contentDescription = null, tint = colors.accentStrong,
                        modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                }
                Text(title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    fontFamily = GsFonts.Product, color = colors.textPrimary,
                    modifier = Modifier.semantics { heading() })
            }
        }
        val detail: @Composable () -> Unit = {
            if (caption != null) {
                Row(verticalAlignment = Alignment.CenterVertically,
                    modifier = if (onCaptionClick != null) Modifier.heightIn(min = 48.dp)
                        .kineticPress().gsGlass(GsGlassRole.CompactControl, RoundedCornerShape(12.dp))
                        .clickable(role = Role.Button, onClickLabel = caption, onClick = onCaptionClick)
                        .padding(horizontal = 10.dp, vertical = 6.dp)
                    else Modifier) {
                    Text(caption, fontSize = 12.sp, fontFamily = GsFonts.Product,
                        color = colors.textSecondary, modifier = Modifier.weight(1f, fill = false))
                    if (onCaptionClick != null) {
                        Spacer(Modifier.width(4.dp))
                        Icon(com.grapsee.gsai.ui.icons.GsIcons.ArrowRight, contentDescription = null,
                            tint = colors.textSecondary, modifier = Modifier.size(17.dp))
                    }
                }
            }
        }
        if (compact) {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                headingContent()
                detail()
                trailing?.invoke()
            }
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.weight(1f)) { headingContent() }
                if (caption != null) Box(Modifier.weight(1f, fill = false)) { detail() }
                trailing?.invoke()
            }
        }
    }
}

/**
 * The 28pt pale circle beside a settings row. One tone per concept, taken
 * from the mocks: peach for identity/features, lilac for appearance/mail,
 * blue for privacy/data, mint for language/green states, rose for destructive.
 */
@Composable
fun RefWellTile(
    icon: ImageVector,
    tone: GsWellTone,
    size: Dp = 40.dp,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .size(size)
            .gsTonalWell(tone, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            icon,
            contentDescription = null,
            tint = gsTonalWellInk(tone),
            modifier = Modifier.size(size * 0.58f),
        )
    }
}

/**
 * The mock's navigation row: leading well slot, title + optional detail, and
 * a trailing slot (chevron, value, toggle). [onClick] null renders a static row.
 *
 * The numbers are measured off the mock's own ink, not assumed. Its rows' text
 * bands (hub, x 130..330 of the card, sequential minima) are 15 / 12 / 14 px
 * tall at 1.654 px/pt, which is a ~12pt title and a ~9pt detail; the band-to-band
 * distance is 70-72 px = **42.3-43.5pt** pitch, the contract's 43.5. The first
 * pass shipped 14/11.5 type in a 52dp row (54.7pt pitch) and the pass after it
 * overshot to 15/12.5 — a quarter of the page's height, twice over. Height and
 * type size together are what a page's silhouette is made of; neither is a
 * detail.
 *
 * The 42.5dp row is the mock's, and it is a real trade against Android's 48dp
 * touch guideline: fidelity won because this is a full-width 353dp target with
 * 11dp of gap on each side, and the mock's own geometry is 43.5.
 */
@Composable
fun RefNavRow(
    title: String,
    subtitle: String? = null,
    onClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    leading: (@Composable () -> Unit)? = null,
    trailing: @Composable () -> Unit = { DefaultChevron() },
    /** Destructive rows (delete, remove, sign out) read in the error ink —
     *  the same treatment Settings' ActionRow gives them. A trash glyph alone
     *  is not a warning at 11sp. */
    danger: Boolean = false,
) {
    val colors = GsTheme.colors
    val base = Modifier
        .fillMaxWidth()
        .heightIn(min = 52.dp)
        .then(
            if (onClick != null) {
                Modifier.kineticPress().clickable(role = Role.Button, onClickLabel = title, onClick = onClick)
            } else {
                Modifier
            }
        )
        // The padding is what makes the ROW 42.5 so the pitch lands on the
        // reference's 43.5: GsFonts.Product's line box is 15.6/12.5pt against
        // the mock's 14/11, so 8.2 above and below closes the difference. It was
        // 3.9 while the type was 15/12.5 — the number moves with the type, and
        // both were measured off the render, not guessed.
        .padding(horizontal = 12.dp, vertical = 9.7.dp)
    RefMeasuredTrailingRow(
        modifier = modifier.then(base),
        leading = {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (leading != null) {
                    leading()
                    Spacer(Modifier.width(11.dp))
                } else {
                    Spacer(Modifier.width(2.dp))
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        title,
                        fontSize = 14.sp,
                        lineHeight = 19.sp,
                        fontWeight = FontWeight.Medium,
                        fontFamily = GsFonts.Product,
                        color = if (danger) colors.error else colors.textPrimary,
                    )
                    if (subtitle != null) {
                        Spacer(Modifier.height(1.dp))
                        Text(
                            subtitle,
                            fontSize = 12.sp,
                            lineHeight = 17.sp,
                            fontFamily = GsFonts.Product,
                            color = colors.textSecondary,
                        )
                    }
                }
            }
        },
        trailing = trailing,
    )
}

/** A right-aligned value on a static row (e.g. "Not set", "Balanced"). */
@Composable
fun RefRowValue(text: String) {
    Text(
        text = text,
        fontSize = 10.5.sp,
        fontFamily = GsFonts.Product,
        color = GsTheme.colors.textTertiary,
    )
}

@Composable
fun DefaultChevron() {
    val colors = GsTheme.colors
    Icon(
        com.grapsee.gsai.ui.icons.GsIcons.ChevronRight,
        contentDescription = null,
        tint = colors.textSecondary,
        modifier = Modifier.size(19.dp),
    )
}

/**
 * The mock's hairline between rows inside one card.
 *
 * Drawn at the contract's `divider_alpha` (0.35): the first pass painted the
 * #F7E7DF token flat, which measured 7.8 L below the card where the mock's own
 * hairlines measure 1.2-1.8 L. A divider four times too dark is a drawn line;
 * the reference's is a whisper.
 */
@Composable
fun RefRowDivider(startIndent: Dp = 50.dp) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = startIndent, end = 12.dp)
            .height(1.dp)
            .background(GsTheme.colors.divider.copy(alpha = if (SettingsStore.highContrast) 1f else 0.45f)),
    )
}

/**
 * The compact pill the mock uses inline ("Upgrade →"): 32pt tall, peach
 * gradient, white label — not the full-width 52dp RefPrimaryButton.
 */
@Composable
fun RefInlinePill(
    label: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    onClick: () -> Unit,
) {
    val colors = GsTheme.colors
    Row(
        modifier = modifier.heightIn(min = 44.dp)
            .kineticPress()
            .gsGlass(GsGlassRole.CompactControl, RoundedCornerShape(999.dp))
            .clickable(role = Role.Button, onClickLabel = label, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
            fontFamily = GsFonts.Product, color = colors.textPrimary)
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = colors.accentStrong, modifier = Modifier.size(17.dp))
        }
    }
}

/** One cell of the memory screen's four-up capability strip. */
data class RefStripTile(
    val icon: ImageVector,
    val tone: GsWellTone,
    val title: String,
    val caption: String,
)

/**
 * The mock's four-up strip: equal columns, hairline dividers between them,
 * each column a well + title + caption.
 */
@Composable
fun RefTileStrip(tiles: List<RefStripTile>, modifier: Modifier = Modifier) {
    val colors = GsTheme.colors
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val scale = LocalDensity.current.fontScale.coerceAtLeast(1f)
        val columns = ((maxWidth + 8.dp) / (76.dp * scale + 8.dp)).toInt().coerceIn(1, 4)
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            tiles.chunked(columns).forEach { group ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    group.forEach { tile ->
                        Column(
                            modifier = Modifier.weight(1f).padding(horizontal = 4.dp, vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            RefWellTile(icon = tile.icon, tone = tile.tone, size = 36.dp)
                            Text(tile.title, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                                fontFamily = GsFonts.Product, color = colors.textPrimary,
                                textAlign = TextAlign.Center)
                            Text(tile.caption, fontSize = 11.sp, lineHeight = 15.sp,
                                fontFamily = GsFonts.Product, color = colors.textSecondary,
                                textAlign = TextAlign.Center)
                        }
                    }
                    repeat(columns - group.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

/** The quiet info card that closes Profile & Preferences and Memory. */
@Composable
fun RefInfoCard(
    text: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    title: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val colors = GsTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .gsGlass(GsGlassRole.CardLight, RoundedCornerShape(20.dp))
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = colors.accentStrong, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(10.dp))
        }
        // Weighted only when a trailing slot competes for the row; otherwise
        // the Column keeps the exact layout every existing screen uses.
        Column(if (trailing != null) Modifier.weight(1f) else Modifier) {
            if (title != null) {
                Text(
                    title,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = GsFonts.Product,
                    color = colors.textPrimary,
                )
                Spacer(Modifier.height(2.dp))
            }
            Text(
                text,
                fontSize = 11.5.sp,
                lineHeight = 15.sp,
                fontFamily = GsFonts.Product,
                color = colors.textTertiary,
            )
        }
        // The notifications/account/subscription mocks bleed a blossom into the
        // right edge of their closing card. The null path keeps the Column
        // unweighted for every screen that already uses this card.
        if (trailing != null) {
            Spacer(Modifier.width(10.dp))
            trailing()
        }
    }
}

/**
 * The settings scaffold: pearl backdrop (light) or the ambient bloom (dark),
 * the mock's back well + title block, and a scrolling content column inset
 * 22dp — the measured card inset (settings-geometry.json, 0.0554 W).
 *
 * Deliberately NOT RefPage: RefPage's back affordance is a bare chevron and
 * its inset is 16dp; both differ from the mocks, and RefPage is composed by
 * ten other screens that must not move.
 */
@Composable
fun RefSettingsPage(
    title: String,
    subtitle: String? = null,
    onBack: () -> Unit,
    headerTrailing: (@Composable () -> Unit)? = null,
    /** The reference's navy ink; null keeps the theme's. */
    ink: Color? = null,
    /** The clean warm canvas — no orb imagery behind these pages. */
    cleanBackdrop: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = GsTheme.colors
    val isDark = LocalGsIsDark.current
    Box(Modifier.fillMaxSize()) {
        if (SettingsStore.highContrast || SettingsStore.backgroundStyle == "Solid" ||
            (cleanBackdrop && isDark)) {
            Box(Modifier.matchParentSize().background(colors.appBackground))
        } else if (cleanBackdrop) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(Color(0xFFFEF5F5), Color(0xFFFEFBFB))
                        )
                    )
            )
        } else if (!isDark && SettingsStore.backgroundStyle == "Blurred") {
            androidx.compose.foundation.Image(
                painter = androidx.compose.ui.res.painterResource(com.grapsee.gsai.R.drawable.gs_home_backdrop),
                contentDescription = null,
                contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                modifier = Modifier.matchParentSize(),
            )
            // The mocks' screen interior is warmer than the shared home
            // backdrop: a peach light enters at the upper right and a rose
            // one breathes at the lower left. Two radial glows over the same
            // bitmap carry that without touching Home's own backdrop.
            Box(
                Modifier
                    .matchParentSize()
                    .drawBehind {
                        drawRect(
                            Brush.radialGradient(
                                listOf(
                                    Color(0xFFFFCCB8).copy(alpha = 0.16f),
                                    Color.Transparent,
                                ),
                                center = Offset(size.width * 0.86f, size.height * 0.24f),
                                radius = size.width * 1.2f,
                            )
                        )
                        drawRect(
                            Brush.radialGradient(
                                listOf(
                                    Color(0xFFFCBFD6).copy(alpha = 0.11f),
                                    Color.Transparent,
                                ),
                                center = Offset(size.width * 0.10f, size.height * 0.86f),
                                radius = size.width * 1.1f,
                            )
                        )
                    }
            )
        } else {
            // Match the global canvas in dark mode, and honor the user's
            // Solid/Gradient appearance selection instead of a photo overlay.
            ReferenceBackdrop(Modifier.matchParentSize(), showBlossom = false)
        }
        BoxWithConstraints(
            Modifier.align(Alignment.TopCenter).safeDrawingPadding()
                .widthIn(max = 720.dp).fillMaxSize(),
        ) {
            val fontScale = LocalDensity.current.fontScale
            val short = maxHeight < 440.dp || (maxHeight < 620.dp && fontScale > 1.25f)
            val inset = if (maxWidth < 300.dp) 12.dp else 22.dp
            val stackTrailing = headerTrailing != null && maxWidth < 320.dp * fontScale.coerceAtLeast(1f)
            val header: @Composable () -> Unit = {
            Column(Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = inset, end = inset, top = 6.dp, bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier
                        .size(44.dp)
                        .gsGlass(GsGlassRole.CompactControl, CircleShape)
                        .clickable(role = Role.Button, onClickLabel = "Back", onClick = onBack),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        com.grapsee.gsai.ui.icons.GsIcons.ChevronLeft,
                        contentDescription = null,
                        tint = colors.textPrimary,
                        modifier = Modifier.size(20.dp),
                    )
                }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = title,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFamily = GsFonts.Product,
                        color = colors.textPrimary,
                        modifier = Modifier.semantics { heading() },
                    )
                    if (!subtitle.isNullOrBlank()) {
                        Text(
                            text = subtitle,
                            fontSize = 11.sp,
                            lineHeight = 13.5.sp,
                            fontFamily = GsFonts.Product,
                            color = colors.textSecondary,
                        )
                    }
                }
                if (headerTrailing != null && !stackTrailing) {
                    Spacer(Modifier.width(8.dp))
                    headerTrailing()
                }
            }
            if (stackTrailing) {
                Box(Modifier.fillMaxWidth().padding(horizontal = inset, vertical = 4.dp),
                    contentAlignment = Alignment.CenterEnd) { headerTrailing?.invoke() }
            }
            }
            }
            Column(Modifier.fillMaxSize()) {
            if (!short) header()
            // Android's default font padding adds ~1.5sp above and below
            // every text line, which made a two-line sheet row 62dp against
            // the mock's measured 56. The six sheets' own kit measures its
            // line boxes; this removes the platform's extra so both agree.
            ProvideTextStyle(
                LocalTextStyle.current.copy(
                    platformStyle = PlatformTextStyle(includeFontPadding = false),
                )
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f)
                        .verticalScroll(rememberScrollState()),
                ) {
                    if (short) header()
                    Column(Modifier.fillMaxWidth().padding(horizontal = inset).padding(bottom = 26.dp), content = content)
                }
            }
            }
        }
    }
}


/** Two-slot native row. Measure the trailing control first and keep it inline
 * whenever the remaining label region is usable. Stack only when necessary.
 * The same composed controls survive rotation and window resizing. */
@Composable
internal fun RefMeasuredTrailingRow(
    modifier: Modifier = Modifier,
    leading: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
) {
    Layout(
        modifier = modifier,
        content = {
            Box { leading() }
            Box { trailing() }
        }
    ) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val tail = measurables[1].measure(loose)
        val gap = if (tail.width == 0 && tail.height == 0) 0 else 8.dp.roundToPx()
        val minimumLabelWidth = (148.dp * fontScale.coerceAtLeast(1f)).roundToPx()
        val stacked = constraints.hasBoundedWidth &&
            constraints.maxWidth - tail.width - gap < minimumLabelWidth
        val headLimit = if (constraints.hasBoundedWidth && !stacked)
            (constraints.maxWidth - tail.width - gap).coerceAtLeast(0)
        else constraints.maxWidth
        val head = measurables[0].measure(loose.copy(maxWidth = headLimit))
        val width = (if (stacked) maxOf(head.width, tail.width)
            else head.width + gap + tail.width).coerceIn(constraints.minWidth, constraints.maxWidth)
        val height = (if (stacked) head.height + gap + tail.height
            else maxOf(head.height, tail.height)).coerceIn(constraints.minHeight, constraints.maxHeight)
        layout(width, height) {
            if (stacked) {
                head.placeRelative(0, 0)
                tail.placeRelative((width - tail.width).coerceAtLeast(0), head.height + gap)
            } else {
                head.placeRelative(0, ((height - head.height) / 2).coerceAtLeast(0))
                tail.placeRelative((width - tail.width).coerceAtLeast(0),
                    ((height - tail.height) / 2).coerceAtLeast(0))
            }
        }
    }
}
