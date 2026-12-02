package com.grapsee.gsai.ui.chat.content

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.GsTheme
import kotlinx.serialization.Serializable
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.round
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan
import java.util.Locale

/**
 * Calculator widget — a real, stateful calculator.
 *
 * The model supplies *numbers and formulas*, never markup: fields become
 * sliders/segmented controls and each output is an expression evaluated on
 * every change. One kind covers unit/currency conversion, loans, mortgages,
 * tax, pricing, budgets, investments, probability, statistics, scientific and
 * date maths.
 */

@Serializable
data class CalcChoice(val label: String = "", val value: Double = 0.0)

@Serializable
data class CalcField(
    val key: String = "",
    val label: String = "",
    val value: Double = Double.NaN,
    val unit: String = "",
    val min: Double? = null,
    val max: Double? = null,
    val step: Double = 1.0,
    val choices: List<CalcChoice> = emptyList()
)

@Serializable
data class CalcOutput(
    val label: String = "",
    val expr: String = "",
    val unit: String = "",
    val format: String = "number",
    val primary: Boolean = false
)

@Serializable
data class CalcPreset(val label: String = "", val values: Map<String, Double> = emptyMap())

@Serializable
data class CalcWidget(
    val type: String = "calculator",
    val title: String = "",
    val fields: List<CalcField> = emptyList(),
    val outputs: List<CalcOutput> = emptyList(),
    val note: String = "",
    val presets: List<CalcPreset> = emptyList()
)

internal val CALC_TYPES = setOf(
    "unit", "currency", "finance", "loan", "mortgage", "pricing", "tax",
    "budget", "investment", "probability", "statistics", "scientific", "datetime", "health"
)

/** Recursive-descent expression evaluator: numbers, variables, + - * / % ^, functions. */
internal object CalcExpr {

    fun eval(expr: String, vars: Map<String, Double>): Double? {
        if (expr.length > 2048) return null
        val parser = Parser(expr, vars)
        return try {
            val v = parser.parse()
            if (!v.isFinite()) null else v
        } catch (_: Exception) {
            null
        }
    }

    private class Parser(private val src: String, private val vars: Map<String, Double>) {
        private var i = 0
        private var depth = 0

        private fun nested(block: () -> Double): Double {
            require(depth < 64) { "Expression nesting limit" }
            depth++
            return try { block() } finally { depth-- }
        }

        fun parse(): Double {
            val value = expression()
            skip()
            require(i == src.length) { "Unexpected trailing input" }
            return value
        }

        fun expression(): Double {
            var v = term()
            while (true) {
                skip()
                when {
                    take('+') -> v += term()
                    take('-') -> v -= term()
                    else -> return v
                }
            }
        }

        private fun term(): Double {
            var v = unary()
            while (true) {
                skip()
                when {
                    take('*') -> v *= unary()
                    take('/') -> {
                        val d = unary()
                        v = if (abs(d) < 1e-12) Double.NaN else v / d
                    }
                    take('%') -> {
                        val d = unary()
                        v = if (abs(d) < 1e-12) Double.NaN else v % d
                    }
                    else -> return v
                }
            }
        }

        private fun unary(): Double {
            skip()
            if (take('-')) return -nested { unary() }
            if (take('+')) return nested { unary() }
            return power()
        }

        private fun power(): Double {
            val base = primary()
            skip()
            if (take('^')) return base.pow(nested { unary() })
            if (i + 1 < src.length && src[i] == '*' && src[i + 1] == '*') {
                i += 2
                return base.pow(nested { unary() })
            }
            return base
        }

        private fun primary(): Double {
            skip()
            if (take('(')) {
                val v = nested { expression() }
                expect(')')
                return v
            }
            if (i < src.length && (src[i].isDigit() || src[i] == '.')) return number()
            val name = ident()
            if (name.isEmpty()) return Double.NaN
            skip()
            if (take('(')) {
                val args = ArrayList<Double>()
                skip()
                if (!take(')')) {
                    do {
                        args += nested { expression() }
                        skip()
                    } while (take(','))
                    expect(')')
                }
                return call(name.lowercase(), args)
            }
            return when (name.lowercase()) {
                "pi" -> Math.PI
                "e" -> Math.E
                else -> vars[name] ?: vars[name.lowercase()] ?: Double.NaN
            }
        }

        private fun call(fn: String, a: List<Double>): Double = when (fn) {
            "sqrt" -> if (a.size != 1 || a[0] < 0) Double.NaN else sqrt(a[0])
            "abs" -> if (a.isEmpty()) Double.NaN else abs(a[0])
            "ln" -> if (a.isEmpty() || a[0] <= 0) Double.NaN else ln(a[0])
            "log", "log10" -> if (a.isEmpty() || a[0] <= 0) Double.NaN else log10(a[0])
            "exp" -> if (a.isEmpty()) Double.NaN else exp(a[0])
            "sin" -> if (a.isEmpty()) Double.NaN else sin(a[0])
            "cos" -> if (a.isEmpty()) Double.NaN else cos(a[0])
            "tan" -> if (a.isEmpty()) Double.NaN else tan(a[0])
            "floor" -> if (a.isEmpty()) Double.NaN else floor(a[0])
            "ceil" -> if (a.isEmpty()) Double.NaN else ceil(a[0])
            "round" -> if (a.isEmpty()) Double.NaN else round(a[0])
            "min" -> a.minOrNull() ?: Double.NaN
            "max" -> a.maxOrNull() ?: Double.NaN
            "pow" -> if (a.size < 2) Double.NaN else a[0].pow(a[1])
            "clamp" -> if (a.size < 3) Double.NaN else a[0].coerceIn(min(a[1], a[2]), max(a[1], a[2]))
            else -> Double.NaN
        }

        private fun number(): Double {
            val start = i
            while (i < src.length && (src[i].isDigit() || src[i] == '.')) i++
            return src.substring(start, i).toDoubleOrNull() ?: Double.NaN
        }

        private fun ident(): String {
            val start = i
            while (i < src.length && (src[i].isLetterOrDigit() || src[i] == '_')) i++
            return src.substring(start, i)
        }

        private fun skip() {
            while (i < src.length && src[i].isWhitespace()) i++
        }

        private fun take(ch: Char): Boolean {
            skip()
            if (i < src.length && src[i] == ch) {
                i++
                return true
            }
            return false
        }

        private fun expect(ch: Char) {
            if (!take(ch)) throw IllegalStateException("expected $ch")
        }
    }
}

internal fun formatCalc(value: Double, format: String, unit: String): String {
    if (value.isNaN() || !value.isFinite()) return "—"
    val fmtLower = format.lowercase().trim()
    val unitLower = unit.lowercase().trim()
    val isCurrency = fmtLower in setOf("money", "currency", "usd") || unitLower in setOf("currency", "money", "usd", "$", "€", "£", "¥")
    val isPercent = fmtLower in setOf("percent", "pct", "%") || unitLower in setOf("percent", "pct", "%")
    val currSymbol = when (unit.trim()) {
        "€", "£", "¥", "$" -> unit.trim()
        "USD", "usd" -> "$"
        else -> if (unit.isBlank() && fmtLower == "usd") "$" else ""
    }
    val body = when {
        isCurrency -> String.format(Locale.US, "%s%,.2f", currSymbol, value)
        isPercent -> {
            val pctVal = if (fmtLower in setOf("percent", "pct")) value * 100.0 else value
            String.format(Locale.US, "%.2f%%", pctVal)
        }
        fmtLower == "integer" -> String.format(Locale.US, "%,.0f", value)
        fmtLower == "compact" -> when {
            abs(value) >= 1_000_000_000 -> String.format(Locale.US, "%.2fB", value / 1_000_000_000)
            abs(value) >= 1_000_000 -> String.format(Locale.US, "%.2fM", value / 1_000_000)
            abs(value) >= 1_000 -> String.format(Locale.US, "%.1fK", value / 1_000)
            else -> String.format(Locale.US, "%.2f", value)
        }
        else -> if (abs(value - round(value)) < 1e-9) String.format(Locale.US, "%,.0f", value)
        else String.format(Locale.US, "%,.2f", value)
    }
    if (isCurrency && currSymbol.isEmpty() && unit.isNotBlank() && unitLower !in setOf("money", "currency")) return "$body $unit"
    if (isCurrency || isPercent || unit.isBlank()) return body
    return "$body $unit"
}

private fun CalcField.accepts(v: Double): Boolean =
    v.isFinite() && (min == null || v >= min) && (max == null || v <= max) &&
        (choices.isEmpty() || choices.any { it.value == v })

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CalcWidgetView(w: CalcWidget, onSendPrompt: ((String) -> Unit)? = null) {
    val c = GsTheme.colors
    val fields = w.fields.filter { it.key.isNotBlank() }
    val defaults = fields.associate { it.key to (if (it.value.isFinite()) it.value else it.choices.firstOrNull()?.value ?: Double.NaN) }
    val values = remember(w) { mutableStateMapOf<String, Double>().apply { putAll(defaults) } }
    val drafts = remember(w) { mutableStateMapOf<String, String>() }

    WidgetCardShell(w.title.ifEmpty { "Calculator" }, w.type) {
        Column(Modifier.padding(top = 6.dp)) {
            if (w.presets.isNotEmpty()) {
                FlowRow(
                    Modifier.fillMaxWidth().padding(bottom = 4.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    w.presets.forEach { preset ->
                        Box(
                            Modifier.clip(RoundedCornerShape(20.dp))
                                .background(c.surface)
                                .clickable {
                                    preset.values.forEach { (k, v) -> if (fields.any { it.key == k && it.accepts(v) }) { values[k] = v; drafts.remove(k) } }
                                }
                                .padding(horizontal = 10.dp, vertical = 5.dp)
                        ) {
                            Text(preset.label, style = MaterialTheme.typography.labelSmall, color = c.textSecondary)
                        }
                    }
                }
            }

            fields.forEach { f ->
                val current = values[f.key] ?: f.value
                if (f.choices.isNotEmpty()) {
                    Text(
                        f.label,
                        style = MaterialTheme.typography.labelSmall,
                        color = c.textTertiary,
                        modifier = Modifier.padding(top = 6.dp)
                    )
                    FlowRow(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                            .background(c.surface).padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                        verticalArrangement = Arrangement.spacedBy(3.dp),
                        maxItemsInEachRow = 3
                    ) {
                        f.choices.forEach { choice ->
                            val selected = abs(current - choice.value) < 1e-9
                            Box(
                                Modifier.clip(RoundedCornerShape(8.dp))
                                    .background(if (selected) c.accent else Color.Transparent)
                                    .clickable(enabled = f.accepts(choice.value)) { values[f.key] = choice.value }
                                    .padding(horizontal = 10.dp, vertical = 7.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    choice.label,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (selected) c.onAccent else c.textSecondary,
                                    maxLines = 1
                                )
                            }
                        }
                    }
                } else {
                    OutlinedTextField(
                        value = drafts[f.key] ?: if (current.isFinite()) current.toString() else "",
                        onValueChange = { raw ->
                            drafts[f.key] = raw
                            values[f.key] = raw.toDoubleOrNull() ?: Double.NaN
                        },
                        label = { Text(f.label) },
                        suffix = { if (f.unit.isNotBlank()) Text(f.unit) },
                        isError = !current.isFinite() || (f.min != null && current < f.min) || (f.max != null && current > f.max),
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        modifier = Modifier.fillMaxWidth().padding(top = 6.dp)
                    )
                    val lo = f.min
                    val hi = f.max
                    if (lo != null && hi != null && lo.isFinite() && hi.isFinite() && hi > lo) {
                        Slider(
                            value = (if (current.isFinite()) current.coerceIn(lo, hi) else lo).toFloat(),
                            onValueChange = { raw ->
                                val v = if (f.step > 0) round((raw.toDouble() - lo) / f.step) * f.step + lo else raw.toDouble()
                                values[f.key] = v.coerceIn(lo, hi)
                                drafts.remove(f.key)
                            },
                            valueRange = lo.toFloat()..hi.toFloat(),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }

            val hasChanged = fields.any { values[it.key]?.toBits() != defaults[it.key]?.toBits() }
            if (hasChanged) {
                Row(
                    Modifier.fillMaxWidth().padding(top = 4.dp),
                    horizontalArrangement = Arrangement.End
                ) {
                    Row(
                        Modifier.clip(RoundedCornerShape(999.dp))
                            .background(c.surface)
                            .clickable {
                                values.putAll(defaults)
                                drafts.clear()
                            }
                            .padding(horizontal = 10.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        NexlyGlyph(name = "refresh", size = 11.dp, color = c.accent)
                        Text(
                            "Reset",
                            style = MaterialTheme.typography.labelSmall,
                            color = c.accent,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }

            val invalidInput = fields.any { f ->
                val v = values[f.key] ?: Double.NaN
                !f.accepts(v)
            }
            if (invalidInput) Text("Enter valid numbers within the supplied limits", color = c.textSecondary)
            val outputs = w.outputs.map { out ->
                out to if (invalidInput) null else CalcExpr.eval(out.expr, values)
            }
            Column(
                Modifier.fillMaxWidth().padding(top = 10.dp).clip(RoundedCornerShape(10.dp))
                    .background(c.surface).padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                outputs.forEach { (out, value) ->
                    val shown = formatCalc(value ?: Double.NaN, out.format, out.unit)
                    if (out.primary) {
                        Text(out.label, style = MaterialTheme.typography.labelSmall, color = c.textTertiary)
                        Text(
                            shown,
                            style = MaterialTheme.typography.headlineSmall,
                            color = c.accent,
                            fontWeight = FontWeight.SemiBold
                        )
                    } else {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(out.label, style = MaterialTheme.typography.bodySmall, color = c.textSecondary)
                            Text(
                                shown,
                                style = MaterialTheme.typography.bodySmall,
                                color = c.textPrimary,
                                fontWeight = FontWeight.Medium
                            )
                        }
                    }
                }
            }

            if (w.note.isNotBlank()) {
                Text(
                    w.note,
                    style = MaterialTheme.typography.labelSmall,
                    color = c.textTertiary,
                    modifier = Modifier.padding(top = 8.dp)
                )
            }

            if (onSendPrompt != null && !invalidInput && outputs.isNotEmpty() && outputs.all { it.second != null }) {
                Text(
                    "Ask about this",
                    style = MaterialTheme.typography.labelMedium,
                    color = c.accent,
                    modifier = Modifier.padding(top = 8.dp).clickable {
                        val summary = values.entries.joinToString(", ") { "${it.key}=${it.value.toString()}" }
                        onSendPrompt("${w.title.ifEmpty { w.type }}: $summary")
                    }
                )
            }
        }
    }
}
