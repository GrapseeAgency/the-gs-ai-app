package com.grapsee.gsai.ui.chat.content

// ---------------------------------------------------------------------------
// Canvas kind — four pointer surfaces. Whiteboard draws real strokes; mindmap
// chips drag and branch; diagram connects boxes with arrows; polygons plots a
// zone over an OFFLINE graticule grid (no map tiles in this client — the
// widget says so instead of pretending). Logical space 0..1 × 0..1 matches
// the web renderer's payload contract.
// ---------------------------------------------------------------------------

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.size
import com.grapsee.gsai.ui.theme.GsTheme
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Size

private val PEN_HUES = listOf(0, 1, 2, 9, 4)

@Composable
internal fun CanvasWidgetView(w: CanvasWidgetData) {
    when (w.surface) {
        "mindmap" -> MindMapSurface(w)
        "diagram" -> DiagramSurface(w)
        "polygons" -> PolygonSurface(w)
        else -> WhiteboardSurface(w)
    }
}

// --- whiteboard --------------------------------------------------------------

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WhiteboardSurface(w: CanvasWidgetData) {
    val strokes = remember(w) { mutableStateListOf<BoardStroke>() }
    var pen by remember(w) { mutableStateOf(0) }
    val currentPen by rememberUpdatedState(pen)
    WidgetCardShell(w.title.ifEmpty { "Whiteboard" }, "canvas") {
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(220.dp)
                .pointerInput(w) {
                    detectDragGestures(
                        onDragStart = { p ->
                            if (size.width > 0 && size.height > 0) strokes.add(BoardStroke(currentPen,
                                mutableStateListOf(p.normalizedIn(size))))
                        },
                        onDrag = { change, _ ->
                            change.consume()
                            if (size.width > 0 && size.height > 0) strokes.lastOrNull()?.points?.add(change.position.normalizedIn(size))
                        }
                    )
                }
        ) {
            strokes.forEach { stroke ->
                if (stroke.points.size >= 2) {
                    val path = Path().apply {
                        moveTo(stroke.points.first().x * size.width, stroke.points.first().y * size.height)
                        stroke.points.drop(1).forEach { lineTo(it.x * size.width, it.y * size.height) }
                    }
                    drawPath(path, seriesInk(PEN_HUES[stroke.pen]), style = Stroke(2.dp.toPx()))
                }
            }
        }
        FlowRow(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            PEN_HUES.forEachIndexed { i, hue ->
                Box(
                    Modifier
                        .size(48.dp)
                        .clickable(role = Role.Button, onClickLabel = "Select pen ${i + 1}") { pen = i }
                        .padding(10.dp)
                        .background(seriesInk(hue), RoundedCornerShape(14.dp))
                        .border(
                            width = if (pen == i) 2.dp else 0.dp,
                            color = GsTheme.colors.textPrimary,
                            shape = RoundedCornerShape(11.dp)
                        )
                )
            }
            TextButton(onClick = { strokes.clear() }) { Text("Clear") }
            Text("${strokes.size} strokes", style = MaterialTheme.typography.labelSmall, color = GsTheme.colors.textTertiary)
        }
    }
}

// --- mindmap -----------------------------------------------------------------

private data class BoardStroke(val pen: Int, val points: MutableList<Offset>)

private fun Offset.normalizedIn(size: IntSize): Offset =
    Offset((x / size.width.coerceAtLeast(1)).coerceIn(0f, 1f), (y / size.height.coerceAtLeast(1)).coerceIn(0f, 1f))

private class MapNodeState(x: Float, y: Float) {
    var x by mutableStateOf(x.takeIf { it.isFinite() }?.coerceIn(0f, 1f) ?: 0.5f)
    var y by mutableStateOf(y.takeIf { it.isFinite() }?.coerceIn(0f, 1f) ?: 0.5f)
}

private fun boundedNodeOrigin(node: MapNodeState, viewport: IntSize, measured: IntSize): IntOffset {
    val maxX = (viewport.width - measured.width).coerceAtLeast(0)
    val maxY = (viewport.height - measured.height).coerceAtLeast(0)
    return IntOffset((node.x * viewport.width - measured.width / 2f).roundToInt().coerceIn(0, maxX),
        (node.y * viewport.height - measured.height / 2f).roundToInt().coerceIn(0, maxY))
}
private fun boundedNodeCenter(node: MapNodeState, viewport: IntSize, measured: IntSize): Offset {
    val origin = boundedNodeOrigin(node, viewport, measured)
    return Offset(origin.x + measured.width / 2f, origin.y + measured.height / 2f)
}

@Composable
private fun MindMapSurface(w: CanvasWidgetData) {
    val nodes = remember(w) {
        mutableStateListOf(
            *w.nodes.take(40).mapIndexed { i, n ->
                MapNodeState(
                    (n.x.takeIf { it > 0f } ?: (0.18f + (i % 4) * 0.22f)),
                    (n.y.takeIf { it > 0f } ?: ((i / 4 + 0.5f) / ((w.nodes.size.coerceIn(1, 40) + 3) / 4)))
                )
            }.ifEmpty { listOf(MapNodeState(0.5f, 0.3f)) }.toTypedArray()
        )
    }
    val labels = remember(w) { mutableStateListOf(*w.nodes.take(40).map { it.label }.ifEmpty { listOf("Idea") }.toTypedArray()) }
    val edges = remember(w) {
        mutableStateListOf(
            *w.edges.filter { it.size >= 2 && it[0] < w.nodes.size.coerceAtLeast(1) && it[1] < w.nodes.size.coerceAtLeast(1) }.toTypedArray()
        )
    }
    var pxSize by remember { mutableStateOf(IntSize.Zero) }
    val nodeSizes = remember(w) { mutableStateMapOf<Int, IntSize>() }
    WidgetCardShell(w.title.ifEmpty { "Mind map" }, "canvas") {
        val physicalCap = with(LocalDensity.current) { 4096.toDp() }
        Box(
            Modifier
                .fillMaxWidth()
                .height((maxOf(240, ((nodes.size + 2) / 3) * 72).dp * LocalDensity.current.fontScale.coerceIn(1f, 2f)).coerceAtMost(physicalCap))
                .clipToBounds()
                .onSizeChanged { pxSize = it }
        ) {
            Canvas(Modifier.fillMaxSize()) {
                edges.forEach { e ->
                    if (e.size < 2) return@forEach
                    val a = nodes.getOrNull(e[0]) ?: return@forEach
                    val b = nodes.getOrNull(e[1]) ?: return@forEach
                    val viewport = IntSize(size.width.roundToInt(), size.height.roundToInt())
                    val ac = boundedNodeCenter(a, viewport, nodeSizes[e[0]] ?: IntSize.Zero)
                    val bc = boundedNodeCenter(b, viewport, nodeSizes[e[1]] ?: IntSize.Zero)
                    val ax = ac.x
                    val ay = ac.y
                    val bx = bc.x
                    val by = bc.y
                    val path = Path().apply {
                        moveTo(ax, ay)
                        cubicTo((ax + bx) / 2f, ay, (ax + bx) / 2f, by, bx, by)
                    }
                    drawPath(path, seriesInk(0).copy(alpha = 0.5f), style = Stroke(2f))
                }
            }
            nodes.forEachIndexed { i, node ->
                val label = labels.getOrElse(i) { "Idea ${i + 1}" }
                Row(
                    Modifier
                        .offset { boundedNodeOrigin(node, pxSize, nodeSizes[i] ?: IntSize.Zero) }
                        .widthIn(max = with(LocalDensity.current) { if (pxSize.width > 0) (pxSize.width * 0.55f).toDp() else 140.dp })
                        .onSizeChanged { if (nodeSizes[i] != it) nodeSizes[i] = it }
                        .pointerInput(i, pxSize) {
                            detectDragGestures { change, dragAmount ->
                                change.consume()
                                if (pxSize.width > 0 && pxSize.height > 0) {
                                    node.x = (node.x + dragAmount.x / pxSize.width).coerceIn(0f, 1f)
                                    node.y = (node.y + dragAmount.y / pxSize.height).coerceIn(0f, 1f)
                                }
                            }
                        }
                ) {
                    Row(
                        Modifier
                            .background(seriesInk(i % 12).copy(alpha = 0.16f), RoundedCornerShape(999.dp))
                            .border(1.dp, seriesInk(i % 12), RoundedCornerShape(999.dp))
                            .clickable {
                                if (nodes.size >= 40) return@clickable
                                val id = nodes.size
                                labels.add("Idea ${id + 1}")
                                nodes.add(MapNodeState((node.x + 0.18f).coerceAtMost(0.9f), (node.y + if (id % 2 == 0) 0.14f else -0.14f).coerceIn(0.08f, 0.9f)))
                                edges.add(arrayListOf(i, id))
                            }
                            .heightIn(min = 48.dp)
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(label, style = MaterialTheme.typography.labelMedium, color = GsTheme.colors.textPrimary, modifier = Modifier.weight(1f, fill = false), maxLines = 3, overflow = TextOverflow.Ellipsis)
                        Text(
                            " +",
                            style = MaterialTheme.typography.labelMedium,
                            color = seriesInk(i % 12),
                            fontWeight = androidx.compose.ui.text.font.FontWeight.Bold
                        )
                    }
                }
            }
        }
        Text(
            "drag chips to move · tap a chip to branch",
            style = MaterialTheme.typography.labelSmall,
            color = GsTheme.colors.textTertiary,
            modifier = Modifier.padding(top = 4.dp)
        )
    }
}

// --- diagram -----------------------------------------------------------------

@Composable
private fun DiagramSurface(w: CanvasWidgetData) {
    val nodes = remember(w) {
        mutableStateListOf(
            *w.nodes.take(40).mapIndexed { i, n ->
                MapNodeState(
                    n.x.takeIf { it > 0f } ?: (0.15f + (i % 3) * 0.3f),
                    n.y.takeIf { it > 0f } ?: ((i / 3 + 0.5f) / ((w.nodes.size.coerceIn(1, 40) + 2) / 3))
                )
            }.ifEmpty { listOf(MapNodeState(0.2f, 0.5f), MapNodeState(0.8f, 0.5f)) }.toTypedArray()
        )
    }
    val labels = remember(w) { w.nodes.map { it.label }.ifEmpty { listOf("Start", "End") } }
    val edges = remember(w) { mutableStateListOf(*w.edges.toTypedArray()) }
    var selected by remember { mutableStateOf(-1) }
    var pxSize by remember { mutableStateOf(IntSize.Zero) }
    val nodeSizes = remember(w) { mutableStateMapOf<Int, IntSize>() }
    WidgetCardShell(w.title.ifEmpty { "Diagram" }, "canvas") {
        val physicalCap = with(LocalDensity.current) { 4096.toDp() }
        Box(
            Modifier
                .fillMaxWidth()
                .height((maxOf(240, ((nodes.size + 2) / 3) * 72).dp * LocalDensity.current.fontScale.coerceIn(1f, 2f)).coerceAtMost(physicalCap))
                .clipToBounds()
                .onSizeChanged { pxSize = it }
        ) {
            Canvas(Modifier.fillMaxSize()) {
                edges.forEach { e ->
                    if (e.size < 2) return@forEach
                    val a = nodes.getOrNull(e[0]) ?: return@forEach
                    val b = nodes.getOrNull(e[1]) ?: return@forEach
                    val viewport = IntSize(size.width.roundToInt(), size.height.roundToInt())
                    val ac = boundedNodeCenter(a, viewport, nodeSizes[e[0]] ?: IntSize.Zero)
                    val bc = boundedNodeCenter(b, viewport, nodeSizes[e[1]] ?: IntSize.Zero)
                    val ax = ac.x
                    val ay = ac.y
                    val bx = bc.x
                    val by = bc.y
                    drawLine(seriesInk(0).copy(alpha = 0.8f), Offset(ax, ay), Offset(bx, by), strokeWidth = 2f)
                    // arrowhead
                    val ang = atan2(by - ay, bx - ax)
                    val head = 10f
                    val p1 = Offset(bx, by)
                    val p2 = Offset(bx - head * cos(ang - 0.5f), by - head * sin(ang - 0.5f))
                    val p3 = Offset(bx - head * cos(ang + 0.5f), by - head * sin(ang + 0.5f))
                    val tri = Path().apply {
                        moveTo(p1.x, p1.y)
                        lineTo(p2.x, p2.y)
                        lineTo(p3.x, p3.y)
                        close()
                    }
                    drawPath(tri, seriesInk(0).copy(alpha = 0.8f))
                }
            }
            nodes.forEachIndexed { i, node ->
                val label = labels.getOrElse(i) { "Step ${i + 1}" }
                val isDecision = label.contains("?")
                Box(
                    Modifier
                        .offset { boundedNodeOrigin(node, pxSize, nodeSizes[i] ?: IntSize.Zero) }
                        .widthIn(max = with(LocalDensity.current) { if (pxSize.width > 0) (pxSize.width * 0.55f).toDp() else 140.dp })
                        .onSizeChanged { if (nodeSizes[i] != it) nodeSizes[i] = it }
                        .pointerInput(i, pxSize) {
                            detectDragGestures { change, dragAmount ->
                                change.consume()
                                if (pxSize.width > 0 && pxSize.height > 0) {
                                    node.x = (node.x + dragAmount.x / pxSize.width).coerceIn(0f, 1f)
                                    node.y = (node.y + dragAmount.y / pxSize.height).coerceIn(0f, 1f)
                                }
                            }
                        }
                ) {
                    Box(
                        Modifier
                            .background(
                                if (selected == i) seriesInk(0) else seriesInk(0).copy(alpha = 0.13f),
                                RoundedCornerShape(if (isDecision) 6.dp else 999.dp)
                            )
                            .border(
                                1.5.dp,
                                if (selected == i) seriesInk(0) else seriesInk(0).copy(alpha = 0.5f),
                                RoundedCornerShape(if (isDecision) 6.dp else 999.dp)
                            )
                            .clickable {
                                if (selected == -1) {
                                    selected = i
                                } else if (selected != i) {
                                    edges.add(arrayListOf(selected, i))
                                    selected = -1
                                } else {
                                    selected = -1
                                }
                            }
                            .heightIn(min = 48.dp)
                            .padding(horizontal = 12.dp, vertical = 7.dp)
                    ) {
                        Text(
                            label,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.labelMedium,
                            color = if (selected == i) GsTheme.colors.appBackground else GsTheme.colors.textPrimary
                        )
                    }
                }
            }
        }
        Text(
            if (selected >= 0) "tap a target node to connect…" else "drag to move · tap two nodes to connect · tap empty ends the chain",
            style = MaterialTheme.typography.labelSmall,
            color = GsTheme.colors.textTertiary,
            modifier = Modifier.padding(top = 4.dp)
        )
        if (edges.isNotEmpty()) {
            TextButton(onClick = { edges.clear() }) { Text("Clear connections (${edges.size})") }
        }
    }
}

// --- polygons (offline graticule — honest: no tiles in this client) ----------

@Composable
private fun PolygonSurface(w: CanvasWidgetData) {
    val verts = remember(w) { mutableStateListOf<Offset>() }
    var area by remember { mutableStateOf(0f) }
    WidgetCardShell(w.title.ifEmpty { "Zone editor" }, "canvas") {
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(230.dp)
                .pointerInput(w) {
                    detectTapGestures { p ->
                        verts.add(p)
                        area = if (verts.size >= 3) polygonAreaKm2(verts.toList(), Size(size.width.toFloat(), size.height.toFloat())) else 0f
                    }
                }
        ) {
            val grid = Color(0x33808080)
            // graticule: 6 x 4 cells
            for (i in 0..6) drawLine(grid, Offset(size.width * i / 6f, 0f), Offset(size.width * i / 6f, size.height), strokeWidth = 1f)
            for (j in 0..4) drawLine(grid, Offset(0f, size.height * j / 4f), Offset(size.width, size.height * j / 4f), strokeWidth = 1f)
            if (verts.size >= 2) {
                val path = Path().apply {
                    moveTo(verts[0].x, verts[0].y)
                    verts.drop(1).forEach { lineTo(it.x, it.y) }
                    if (verts.size >= 3) close()
                }
                drawPath(path, seriesInk(2).copy(alpha = 0.22f))
                drawPath(path, seriesInk(2), style = Stroke(2f))
            }
            verts.forEach { v -> drawCircle(seriesInk(2), radius = 4f, center = v) }
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(
                if (verts.size >= 3) "≈ ${"%.2f".format(area)} km²" else "${verts.size} vertices",
                style = MaterialTheme.typography.labelSmall,
                color = GsTheme.colors.textSecondary
            )
            TextButton(onClick = { verts.clear(); area = 0f }) { Text("Reset") }
        }
        Text(
            "offline graticule grid — this client renders zones without map tiles",
            style = MaterialTheme.typography.labelSmall,
            color = GsTheme.colors.textTertiary
        )
    }
}

/** Planar shoelace over the graticule: 6x4 cells at ~1.1 km per cell. */
private fun polygonAreaKm2(points: List<Offset>, size: androidx.compose.ui.geometry.Size): Float {
    if (points.size < 3 || size.width <= 0f || size.height <= 0f) return 0f
    var sum = 0f
    for (i in points.indices) {
        val a = points[i]
        val b = points[(i + 1) % points.size]
        sum += a.x * b.y - b.x * a.y
    }
    val pxArea = abs(sum) / 2f
    val cellW = size.width / 6f
    val cellH = size.height / 4f
    return pxArea * (1.1f / cellW) * (1.1f / cellH)
}
