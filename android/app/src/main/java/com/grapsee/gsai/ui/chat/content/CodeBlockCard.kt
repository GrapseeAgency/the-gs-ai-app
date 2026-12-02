package com.grapsee.gsai.ui.chat.content

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.ui.semantics.Role
import com.grapsee.gsai.ui.theme.kineticPress
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import kotlinx.coroutines.launch
import androidx.compose.runtime.key
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.grapsee.gsai.ui.theme.GsTheme
import kotlinx.coroutines.delay
import com.grapsee.gsai.ui.icons.GsIcons

internal data class CodeRunResult(
    val output: String,
    val error: String? = null
)

/** Strict JSON lexical checks in addition to the AST parser. Generic JSON
 * primitives must not silently accept NaN, bare words or leading-zero numbers. */
internal fun validateCodeJsonSourceAndroid(source: String): String {
    require(source.length <= 256_000) { "JSON validation limit is 256000 characters" }
    var quoted = false
    var depth = 0
    var i = 0
    while (i < source.length) {
        val c = source[i]
        if (quoted) {
            when (c) {
                '"' -> quoted = false
                '\\' -> {
                    i++
                    require(i < source.length) { "Incomplete JSON escape" }
                    if (source[i] == 'u') {
                        require(i + 4 < source.length && (1..4).all { source[i + it] in "0123456789abcdefABCDEF" }) { "Invalid Unicode escape" }
                        i += 4
                    } else require(source[i] in "\"\\/bfnrt") { "Invalid JSON escape" }
                }
                else -> require(c >= ' ') { "Unescaped control character in JSON string" }
            }
        } else when (c) {
            '"' -> quoted = true
            '{', '[' -> { depth++; require(depth <= 128) { "JSON nesting limit is 128" } }
            '}', ']' -> { depth--; require(depth >= 0) { "Unexpected closing delimiter" } }
        }
        i++
    }
    require(!quoted && depth == 0) { "Incomplete JSON document" }
    val value = kotlinx.serialization.json.Json.parseToJsonElement(source)
    val number = Regex("""-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?""")
    fun validate(node: kotlinx.serialization.json.JsonElement) {
        when (node) {
            is kotlinx.serialization.json.JsonObject -> node.values.forEach { validate(it) }
            is kotlinx.serialization.json.JsonArray -> node.forEach { validate(it) }
            is kotlinx.serialization.json.JsonPrimitive -> require(node.isString || node.content in setOf("true", "false", "null") || number.matches(node.content)) { "Invalid JSON primitive" }
        }
    }
    validate(value)
    return kotlinx.serialization.json.Json { prettyPrint = true }
        .encodeToString(kotlinx.serialization.json.JsonElement.serializer(), value)
}

internal fun executeCodePreview(language: String?, code: String): CodeRunResult {
    val lang = (language ?: "code").lowercase().trim()
    val trimmed = code.trim()
    if (trimmed.isEmpty()) return CodeRunResult("", if (lang == "json") "JSONSyntaxError: expected a JSON value" else "Not executed: empty snippet")

    if (lang == "json") {
        return try {
            CodeRunResult(validateCodeJsonSourceAndroid(code))
        } catch (t: Throwable) {
            CodeRunResult(output = "", error = "JSONSyntaxError: ${t.message ?: "Invalid JSON"}")
        }
    }

    if (lang in setOf("py", "python", "python3")) {
        return CodeRunResult("", "Not executed: no Python runtime is available here. Copy this source into a Python environment.")
    }
    if (lang in setOf("sql", "sqlite", "postgres", "postgresql", "mysql")) {
        return CodeRunResult("", "Not executed: no database is connected. Copy this SQL into your database client.")
    }
    return CodeRunResult("", "Not executed: no ${lang.uppercase()} runtime is available here.")
}

/**
 * Fenced code block — upgraded to match Screenshots 1 & 2 (04. Code Blocks &
 * 05. Code Execution): deep indigo code card (#221F3B), language badge,
 * line-number gutter (1..N), expand/collapse & edit controls, bottom execution
 * bar ([▷ Run in Browser] / [▷ Run Code]), and terminal-style output drawer
 * with ● Success / ● Error status and ↻ Rerun control.
 */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun CodeBlockCard(
    language: String?,
    code: String,
    open: Boolean,
    sourceStart: Int? = null,
    onCopyCode: (String) -> Unit
) {
    val responseActions = LocalResponseCodeActions.current
    val responsePreviewScope = LocalReactPreviewScope.current
    val localPreviewScope = remember { java.util.UUID.randomUUID().toString() }
    val sourceId = remember(code, language, sourceStart) { sourceStart ?: Any() }
    var copied by remember { mutableStateOf(false) }
    var sandboxMode by remember(code, language) { mutableStateOf(false) }
    var sandboxSource by remember(code, language) { mutableStateOf("") }
    var editing by remember(code, language) { mutableStateOf(false) }
    var editorDraft by remember(code, language) { mutableStateOf("") }
    var editorEncoded by remember(code, language) { mutableStateOf(false) }
    var editorError by remember(code, language) { mutableStateOf<String?>(null) }
    var currentCode by remember(code, language) { mutableStateOf(responseActions?.source(sourceId)?.second ?: code) }
    var expanded by remember(code, language) { mutableStateOf(false) }
    var runResult by remember(code, language) { mutableStateOf<CodeRunResult?>(null) }
    var runCount by remember(code, language) { mutableStateOf(0) }

    LaunchedEffect(copied) {
        if (copied) {
            delay(1500)
            copied = false
        }
    }
    val latestSource = rememberUpdatedState(currentCode)
    val bringIntoView = remember { BringIntoViewRequester() }
    val scope = rememberCoroutineScope()
    DisposableEffect(responseActions, sourceId, open) {
        if (!open) responseActions?.register(sourceId, ResponseCodeActions.Entry(language, { latestSource.value }, {
            val source = latestSource.value
            editorEncoded = CodeDisplay.requiresEncoding(source)
            editorDraft = if (editorEncoded) CodeDisplay.encodeEditor(source) else source
            editorError = null
            editing = true
            scope.launch {
                androidx.compose.runtime.withFrameNanos { }
                bringIntoView.bringIntoView()
            }
        }))
        onDispose { responseActions?.remove(sourceId) }
    }
    val themeColors = GsTheme.colors
    val colors = remember(themeColors) {
        val dark = com.grapsee.gsai.ui.theme.darkGsColors()
        themeColors.copy(codeText = dark.codeText, codeKeyword = dark.codeKeyword, codeString = dark.codeString, codeComment = dark.codeComment, codeNumber = dark.codeNumber)
    }
    val wrapCode = LocalNexlyCodeWrap.current
    val allLines = remember(currentCode) { currentCode.lines() }
    val isCollapsible = allLines.size > 14
    val visibleCode = remember(currentCode, expanded, isCollapsible) {
        if (isCollapsible && !expanded) allLines.take(12).joinToString("\n") else currentCode
    }
    val visibleLineCount = remember(visibleCode) { visibleCode.lines().size.coerceAtLeast(1) }
    val lineNumbersText = remember(visibleLineCount) {
        (1..visibleLineCount).joinToString("\n")
    }

    val displayCode = remember(visibleCode) { CodeDisplay.escape(visibleCode) }
    val highlighted = remember(displayCode, language, colors, open) {
        when {
            visibleCode.isBlank() -> AnnotatedString("…")
            open -> AnnotatedString(displayCode)
            else -> highlightCode(displayCode, language, colors)
        }
    }

    val langLabel = (language ?: "code").trim().ifBlank { "code" }
    val lowerLang = langLabel.lowercase()
    val isReact = lowerLang in setOf("jsx", "tsx", "react")
    val isBrowserLang = isReact || lowerLang in setOf("html", "htm", "svg", "js", "javascript", "node")
    val supportsExecution = isBrowserLang || lowerLang == "json"

    Surface(
        shape = RoundedCornerShape(14.dp),
        color = Color(0xFF221F3B),
        modifier = Modifier
            .fillMaxWidth()
            .bringIntoViewRequester(bringIntoView)
            .border(1.dp, Color(0xFF36315C), RoundedCornerShape(14.dp))
            .semantics {
                contentDescription = if (language != null) "Code block, ${NexlyIcons.cleanPlainText(language)}" else "Code block"
            }
    ) {
        Column {
            // Keep the language and copy control visible; longer editor
            // actions wrap instead of squeezing the language out of the row.
            Column(Modifier.fillMaxWidth().background(Color(0xFF1B1830))
                .padding(horizontal = 10.dp, vertical = 5.dp)) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    NexlyGlyph(name = "code", size = 19.dp, color = Color(0xFFC5BCFF),
                        modifier = Modifier.padding(end = 7.dp))
                    Text(
                        text = NexlyIcons.cleanPlainText(langLabel.replaceFirstChar { it.uppercase() }),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                        color = Color(0xFFE6E1FF), modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = { onCopyCode(currentCode); copied = true },
                        enabled = currentCode.isNotBlank() && editorError == null,
                        modifier = Modifier.size(44.dp).kineticPress(),
                    ) {
                        Box(Modifier.size(38.dp)
                            .background(Brush.verticalGradient(listOf(Color(0x605C517D), Color(0x245C517D))), CircleShape)
                            .border(1.dp, Brush.verticalGradient(listOf(Color(0x99E1D8FF), Color(0x33E1D8FF))), CircleShape),
                            contentAlignment = Alignment.Center) {
                            Icon(if (copied) GsIcons.Check else GsIcons.Copy,
                                contentDescription = if (copied) "Copied" else "Copy code",
                                tint = if (editorError != null || currentCode.isBlank()) Color(0xFF8E89B4)
                                    else if (copied) Color(0xFF86EFAC) else Color(0xFFE6E1FF),
                                modifier = Modifier.size(21.dp))
                        }
                    }
                }
                if (!open && (isCollapsible || currentCode.isNotBlank() || editing || currentCode != code || editorError != null)) {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (isCollapsible && !editing) {
                            CodeToolbarAction(if (expanded) "Collapse" else "Expand (${allLines.size})") { expanded = !expanded }
                        }
                        if (currentCode.isNotBlank() || editing) {
                            CodeToolbarAction(if (editing) "Done" else "Edit", enabled = editorError == null) {
                                if (!editing) {
                                    editorEncoded = CodeDisplay.requiresEncoding(currentCode)
                                    editorDraft = if (editorEncoded) CodeDisplay.encodeEditor(currentCode) else currentCode
                                    editorError = null
                                }
                                editing = !editing
                            }
                        }
                        if (currentCode != code || editorError != null) {
                            CodeToolbarAction("Reset") {
                                currentCode = code; editing = false; editorDraft = ""; editorError = null
                                editorEncoded = false; sandboxMode = false; runResult = null; runCount = 0
                            }
                        }
                    }
                }
            }

            // Line numbers + syntax-highlighted or editable code surface
            val vScroll = rememberScrollState()
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 320.dp)
                    .padding(horizontal = 10.dp, vertical = 10.dp)
                    .verticalScroll(vScroll)
            ) {
                Row(modifier = Modifier.fillMaxWidth()) {
                    Text(
                        text = lineNumbersText,
                        style = MaterialTheme.typography.bodySmall.copy(
                            fontFamily = FontFamily.Monospace,
                            lineHeight = 19.sp
                        ),
                        color = Color(0xFF6E6996),
                        textAlign = TextAlign.End,
                        modifier = Modifier
                            .width(24.dp)
                            .padding(end = 8.dp)
                    )
                    if (editing) {
                        BasicTextField(
                            value = editorDraft,
                            onValueChange = { draft ->
                                // Output belongs to the previous source, not the edited draft.
                                sandboxMode = false
                                runResult = null
                                copied = false
                                if (!editorEncoded && CodeDisplay.requiresEncoding(draft)) {
                                    editorEncoded = true
                                    editorDraft = CodeDisplay.encodeEditor(draft)
                                    currentCode = draft
                                    editorError = null
                                } else {
                                    editorDraft = CodeDisplay.escape(draft)
                                    runCatching { if (editorEncoded) CodeDisplay.decodeEditor(draft) else draft }
                                        .onSuccess { currentCode = it; editorError = null }
                                        .onFailure { editorError = "Enter one valid JSON source string. Invalid drafts cannot run." }
                                }
                            },
                            textStyle = TextStyle(
                                fontFamily = FontFamily.Monospace,
                                fontSize = 12.sp,
                                lineHeight = 19.sp,
                                color = Color(0xFFEEEBFF)
                            ),
                            modifier = Modifier.weight(1f)
                        )
                    } else {
                        FluidResponseText(
                            text = highlighted,
                            animate = open,
                            style = MaterialTheme.typography.bodySmall.copy(
                                fontFamily = FontFamily.Monospace,
                                lineHeight = 19.sp
                            ),
                            color = Color(0xFFEEEBFF),
                            softWrap = wrapCode,
                            modifier = Modifier
                                .weight(1f)
                                .then(
                                    if (wrapCode) Modifier
                                    else Modifier.horizontalScroll(rememberScrollState())
                                )
                        )
                    }
                }
            }

            if (CodeDisplay.requiresEncoding(currentCode)) {
                Text("Unicode symbols are shown as escapes; Copy and Run keep original source.", color = Color(0xFFC5BCFF), fontSize = 11.sp)
            }
            if (editing && editorEncoded) {
                Text("Unicode-safe editor: edit one JSON-encoded source string.", color = Color(0xFFC5BCFF), fontSize = 11.sp)
            }
            editorError?.let { Text(it, color = Color(0xFFFCA5A5), fontSize = 11.sp) }
            fun executeCurrentSource() {
                sandboxMode = false
                runResult = null
                if (editorError != null) {
                    runResult = CodeRunResult("", "Not executed: correct the JSON-encoded source draft first.")
                } else if (supportsExecution) {
                    runCount += 1
                    if (isBrowserLang) {
                        sandboxSource = currentCode
                        sandboxMode = true
                    } else {
                        runResult = executeCodePreview(language, currentCode)
                    }
                }
            }
            // Execution controls wrap on narrow native chat columns.
            if (!open && currentCode.isNotBlank()) {
                FlowRow(
                    modifier = Modifier.fillMaxWidth().background(Color(0xFF1B1830))
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    if (supportsExecution) {
                        CodeToolbarAction(
                            if (isBrowserLang) "Run in Browser" else "Validate JSON",
                            enabled = editorError == null,
                            primary = true,
                            onClick = ::executeCurrentSource,
                        )
                    }
                    val result = runResult
                    if (result != null) {
                        Text(if (result.error != null) "Error" else "Success",
                            fontSize = 12.sp, fontWeight = FontWeight.Bold,
                            color = if (result.error != null) Color(0xFFFCA5A5) else Color(0xFF86EFAC),
                            modifier = Modifier.padding(vertical = 14.dp))
                        CodeToolbarAction("Rerun", enabled = supportsExecution && editorError == null,
                            onClick = ::executeCurrentSource)
                    }
                    Text("${allLines.size} lines", fontSize = 12.sp, color = Color(0xFFC5BCFF),
                        modifier = Modifier.padding(vertical = 14.dp))
                }
            }

            // Terminal-style Execution Output Drawer (05. Code Execution)
            val activeResult = runResult
            if (activeResult != null) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(Color(0xFF141124))
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    verticalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "$ run $lowerLang (run #$runCount)",
                            fontSize = 10.5.sp,
                            fontFamily = FontFamily.Monospace,
                            color = Color(0xFF8E89B4)
                        )
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                            modifier = Modifier.heightIn(min = 44.dp).kineticPress()
                                .clickable(role = Role.Button, onClickLabel = "Clear output") { runResult = null }
                                .padding(horizontal = 8.dp)
                        ) {
                            NexlyGlyph(
                                name = "x",
                                size = 11.dp,
                                color = Color(0xFF8E89B4)
                            )
                            Text(
                                text = "Clear",
                                fontSize = 10.5.sp,
                                color = Color(0xFF8E89B4)
                            )
                        }
                    }
                    if (activeResult.output.isNotBlank()) {
                        Text(
                            text = CodeDisplay.escape(activeResult.output),
                            style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                            color = Color(0xFFD8F3DC)
                        )
                    }
                    if (activeResult.error != null) {
                        Text(
                            text = CodeDisplay.escape(activeResult.error),
                            style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                            color = Color(0xFFFCA5A5),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .background(Color(0xFFEF4444).copy(alpha = 0.14f))
                                .border(1.dp, Color(0xFFEF4444).copy(alpha = 0.35f), RoundedCornerShape(8.dp))
                                .padding(8.dp)
                        )
                    }
                }
            }

            if (!open && !supportsExecution) {
                Text(
                    text = "Source only: no ${NexlyIcons.cleanPlainText(lowerLang)} runtime is available in this app. Copy this source into a compatible environment; no execution has occurred here.",
                    fontSize = 12.sp,
                    color = Color(0xFFD8D2EB),
                    modifier = Modifier.fillMaxWidth().padding(12.dp)
                )
            }

            if (sandboxMode && !open) {
                key(runCount) {
                    if (isReact) ReactPreviewAndroid(source = sandboxSource, scope = "${responsePreviewScope ?: localPreviewScope}:${sourceStart ?: 0}")
                    else CodeSandboxView(code = sandboxSource, language = language ?: "javascript")
                }
            }

            // Visual Data Plot Preview (Screenshot 1: Revenue Trend mini bar chart from Python/JS code)
            val embeddedSeries = remember(currentCode) { extractCodeSeriesPreview(currentCode) }
            if (!open && editorError == null && embeddedSeries != null) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(Color(0xFFF7F4FF))
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "${embeddedSeries.first} · source data (not execution)",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color(0xFF221A47)
                    )
                    val maxVal = (embeddedSeries.second.maxOfOrNull { it.second } ?: 1.0).coerceAtLeast(1.0)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(74.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.Bottom
                    ) {
                        embeddedSeries.second.forEach { (label, value) ->
                            val frac = (value / maxVal).toFloat().coerceIn(0f, 1f)
                            Column(
                                modifier = Modifier.weight(1f),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.Bottom
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth(0.68f)
                                        .height((48f * frac).dp)
                                        .clip(RoundedCornerShape(topStart = 5.dp, topEnd = 5.dp))
                                        .background(Color(0xFF6C4CF6))
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    text = label,
                                    fontSize = 10.sp,
                                    color = Color(0xFF5E5680)
                                )
                            }
                        }
                    }
                }
            }

        }
    }
}

@Composable
private fun CodeToolbarAction(label: String, enabled: Boolean = true, primary: Boolean = false, onClick: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Box(Modifier.heightIn(min = 44.dp)
        .then(if (enabled) Modifier.kineticPress() else Modifier)
        .background(if (primary && enabled) Color(0xFF5B3DD7) else Color(0x285C517D), shape)
        .border(1.dp, Color(0x665C517D), shape)
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
        .padding(horizontal = 10.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center) {
        Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
            color = if (!enabled) Color(0xFF8E89B4) else if (primary) Color.White else Color(0xFFE6E1FF))
    }
}

private fun extractCodeSeriesPreview(code: String): Pair<String, List<Pair<String, Double>>>? {
    val labelMatch = Regex("['\"](?:Month|Label|Category|Quarter|Day|Year)s?['\"]\\s*:\\s*\\[([^\\]]+)]", RegexOption.IGNORE_CASE)
        .find(code)
    val valueMatch = Regex("['\"](Revenue|Sales|Value|Score|Users|Growth|Amount)s?['\"]\\s*:\\s*\\[([^\\]]+)]", RegexOption.IGNORE_CASE)
        .find(code)
    if (labelMatch == null || valueMatch == null) return null
    val seriesName = valueMatch.groupValues[1].replaceFirstChar { it.uppercase() } + " Trend"
    val labels = labelMatch.groupValues[1].split(',').map {
        it.trim().trim('\'', '"')
    }
    val values = valueMatch.groupValues[2].split(',').map {
        it.trim().toDoubleOrNull() ?: return null
    }
    // Never silently drop an invalid observation, truncate a mismatched
    // series, or turn a negative number into a positive bar.
    if (labels.size !in 2..20 || labels.size != values.size || labels.any { it.isBlank() } ||
        values.any { !it.isFinite() || it < 0.0 }) return null
    val pairs = labels.zip(values)
    return seriesName to pairs
}

