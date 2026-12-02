package com.grapsee.gsai.ui.chat.content

import android.content.Context
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import androidx.compose.runtime.key
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.produceState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.security.MessageDigest

val LocalReactPreviewScope = staticCompositionLocalOf<String?> { null }

object ReactPreviewRuntimeAndroid {
    @Volatile private var cachedTemplate: String? = null
    fun document(context: Context, source: String): String {
        val template = cachedTemplate ?: synchronized(this) {
            cachedTemplate ?: context.assets.open("react-preview-runtime.json").bufferedReader().use {
                JSONObject(it.readText()).getString("template")
            }.also { cachedTemplate = it }
        }
        val policy = context.assets.open("emoji-dom-policy.json").bufferedReader().use { JSONObject(it.readText()).getString("script") }
        return template.replace("<head>", "<head><script>" + policy.replace("</script", "<\\/script") + "</script>")
            .replace("__GS_REACT_STORAGE_BOOTSTRAP__", "")
            .replace("__GS_REACT_SOURCE_LITERAL__", JSONObject.quote(source).replace("<", "\\u003c"))
    }
    fun origin(scope: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(scope.toByteArray(Charsets.UTF_8))
        val hash = digest.joinToString("") { "%02x".format(it.toInt() and 255) }.take(48)
        return "https://gs-react-$hash.invalid/"
    }
}

/** A real renderer, with no JS/native bridge or app-origin access. Persistent
 * WebView storage is isolated by the trusted response/snippet origin. */
@Composable
fun ReactPreviewAndroid(source: String, scope: String) {
    val context = LocalContext.current
    val document by produceState<Pair<String, String>?>(null, context, source) {
        val prepared = withContext(Dispatchers.IO) {
            try { ReactPreviewRuntimeAndroid.document(context, source) }
            catch (_: Exception) { "<p>Not executed: the offline React runtime is unavailable.</p>" }
        }
        value = source to prepared
    }
    val origin = remember(scope) { ReactPreviewRuntimeAndroid.origin(scope) }
    var expanded by remember(scope) { mutableStateOf(false) }
    var failed by remember(scope, source) { mutableStateOf(false) }
    var attempt by remember(scope, source) { mutableStateOf(0) }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val width = if (constraints.hasBoundedWidth) maxWidth else 320.dp
        val physicalCap = with(androidx.compose.ui.platform.LocalDensity.current) { 4096.toDp() }
        val baseHeight = (width * 1.05f).coerceIn(220.dp, 520.dp).coerceAtMost(physicalCap)
        Column(Modifier.fillMaxWidth()) {
        TextButton(onClick = { expanded = !expanded }, modifier = Modifier.heightIn(min = 48.dp)) {
            Text(if (expanded) "Compact preview" else "Expand preview")
        }
    val prepared = document?.takeIf { it.first == source }?.second
    if (failed) {
        Text("The preview renderer stopped. Retry to reopen it.")
        TextButton(onClick = { attempt++; failed = false }, modifier = Modifier.heightIn(min = 48.dp)) { Text("Retry preview") }
    } else if (prepared == null) {
        Text("Preparing preview…", modifier = Modifier.heightIn(min = 48.dp))
    } else key(scope, source, attempt) {
    val lifetime = remember { java.util.concurrent.atomic.AtomicBoolean(true) }
    DisposableEffect(Unit) { onDispose { lifetime.set(false) } }
    AndroidView(
        modifier = Modifier.fillMaxWidth().height(if (expanded) (baseHeight * 1.6f).coerceAtMost(minOf(900.dp, physicalCap)) else baseHeight),
        factory = { ctx -> RecoverablePreviewWebView(ctx).apply {
            settings.javaScriptEnabled = true
            settings.useWideViewPort = true
            settings.loadWithOverviewMode = false
            isHorizontalScrollBarEnabled = true
            isVerticalScrollBarEnabled = true
            settings.domStorageEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            settings.javaScriptCanOpenWindowsAutomatically = false
            settings.mixedContentMode = android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
            webViewClient = object : WebViewClient() {
                override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                    (view as? RecoverablePreviewWebView)?.markRendererGone()
                    if (lifetime.get()) failed = true
                    return true
                }
                override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                    if (request.isForMainFrame && lifetime.get()) failed = true
                }
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse =
                    WebResourceResponse("text/plain", "UTF-8", ByteArrayInputStream(ByteArray(0)))
            }
        } },
        update = { view ->
            val identity = scope to source
            if (!view.rendererGone && view.tag != identity) {
                view.tag = identity
                view.loadDataWithBaseURL(origin, prepared, "text/html", "UTF-8", null)
            }
        },
        onReset = null,
        onRelease = { lifetime.set(false); it.releasePreview() }
    )
    }
        }
    }
}
