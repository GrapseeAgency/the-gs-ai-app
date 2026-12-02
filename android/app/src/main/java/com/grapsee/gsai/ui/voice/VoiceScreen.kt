package com.grapsee.gsai.ui.voice

import com.grapsee.gsai.ui.components.GsGlassRole

import com.grapsee.gsai.ui.components.argentComponentBorder
import com.grapsee.gsai.ui.components.gsGlass

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.UtteranceProgressListener
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.grapsee.gsai.ui.theme.kineticPress
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.app.ActivityCompat
import com.grapsee.gsai.data.tts.TtsFocus
import com.grapsee.gsai.ui.components.GsChip
import com.grapsee.gsai.ui.components.RefIconButton
import com.grapsee.gsai.ui.theme.GsHaptics
import com.grapsee.gsai.ui.theme.GsMotion
import com.grapsee.gsai.ui.theme.GsTheme
import com.grapsee.gsai.ui.theme.gsHaptic
import com.grapsee.gsai.ui.icons.GsIcons

/**
 * Honest engine states. Every status line the user can ever see maps to what
 * the recognizer is actually doing — voice mode never performs "Listening…"
 * with the microphone off.
 */
internal enum class VoicePhase {
    Idle,        // mic not started yet — one tap begins
    Listening,   // recognizer live, partial words stream in
    Processing,  // end of speech captured, waiting for the final result
    Result,      // transcript final — actions unlocked
    Paused,      // user muted an active session
    Denied,      // RECORD_AUDIO refused — path to Settings, no fake listening
    Unavailable, // device has no speech service at all
    NoSpeech,    // timeout / nothing intelligible said
    Error        // recognizer failed (offline engine, busy system, …)
}

/**
 * Full-screen voice mode, in the reference language: the global bloom stays
 * visible (no opaque scrim), the transcript is one cream-glass card, and the
 * only accent fills are the live microphone and the send action. On-device
 * SpeechRecognizer drives the live transcript, TextToSpeech reads a finished
 * transcript back, and the result hands off to a brand-new chat via the
 * prefill route. The waveform only breathes while the microphone is open.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun VoiceScreen(
    onBack: () -> Unit,
    onOpenPosition: () -> Unit = {},
    // Result hand-off: opens a new chat seeded with the spoken text.
    onSendToChat: (String) -> Unit = {}
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    // Platform touch confirmation for committed actions (send/copy).
    val view = LocalView.current
    val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current

    var phase by remember { mutableStateOf(VoicePhase.Idle) }
    // Live text while listening; final text once the result lands.
    var transcript by remember { mutableStateOf("") }
    var finalTranscript by remember { mutableStateOf("") }
    var speakerOn by remember { mutableStateOf(false) }
    var playbackActive by remember { mutableStateOf(false) }
    // Permission state survives recomposition so re-entry skips the prompt.
    var micGranted by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
        )
    }
    var sessionTick by remember { mutableStateOf(0) } // restart handle for a fresh listen

    // Real microphone level, fed by RecognitionListener.onRmsChanged while the
    // mic is open. Held as a Float state so the waveform reads it in the draw
    // phase — the bars track actual loudness without ever recomposing.
    val rmsLevel = remember { mutableStateOf(0f) }
    // Capability probe: some OEM recognizers never invoke onRmsChanged. The
    // first callback flips this true; while the mic is open and it is still
    // false, the ring uses silence rather than inventing microphone readings.
    val rmsSeen = remember { mutableStateOf(false) }

    // Read-aloud engine for the speaker toggle — same discipline as chat: the
    // engine is wrapped in the shared audio-focus helper (focus before speak,
    // abandon on stop/shutdown, stop on focus loss), silent when the device
    // has no engine, shut down when the screen leaves.
    var ttsReady by remember { mutableStateOf(false) }
    val tts = remember {
        TtsFocus(
            context,
            onReady = { ttsReady = it },
            onStoppedByFocusLoss = { speakerOn = false; playbackActive = false }
        )
    }
    DisposableEffect(tts) {
        tts.engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                android.os.Handler(android.os.Looper.getMainLooper()).post {
                    if (tts.isActiveUtterance(utteranceId)) playbackActive = true
                }
            }
            override fun onDone(utteranceId: String?) {
                if (tts.finishUtterance(utteranceId)) {
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        if (!tts.hasActiveUtterance()) {
                            speakerOn = false
                            playbackActive = false
                        }
                    }
                }
            }
            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                onDone(utteranceId)
            }
            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                if (tts.finishUtterance(utteranceId)) {
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        if (!tts.hasActiveUtterance()) {
                            speakerOn = false
                            playbackActive = false
                        }
                    }
                }
            }
        })
        onDispose { tts.shutdown() }
    }

    // The recognizer lives exactly as long as the screen does. Recreated on
    // demand for each fresh listen; destroyed with the screen — nothing keeps
    // listening (or holds the mic) after voice mode closes.
    val recognizer = remember { mutableStateOf<SpeechRecognizer?>(null) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    fun releaseRecognizer() {
        val previous = recognizer.value
        // Invalidate the session BEFORE cancel/destroy: platform callbacks
        // may arrive after either call, including a result from the old mic.
        recognizer.value = null
        previous?.let {
            runCatching { it.cancel() }
            runCatching { it.destroy() }
        }
        rmsSeen.value = false
        rmsLevel.value = 0f
    }
    DisposableEffect(lifecycle, tts) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) {
                releaseRecognizer()
                if (phase == VoicePhase.Listening || phase == VoicePhase.Processing) phase = VoicePhase.Paused
                tts.stop()
                playbackActive = false
                speakerOn = false
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            releaseRecognizer()
        }
    }

    fun beginListening() {
        if (!lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) return
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            phase = VoicePhase.Unavailable
            return
        }
        releaseRecognizer()
        tts.stop()
        playbackActive = false
        speakerOn = false
        val newRecognizer = runCatching { SpeechRecognizer.createSpeechRecognizer(context) }
            .getOrElse {
                phase = VoicePhase.Unavailable
                return
            }
        fun currentSession(): Boolean = recognizer.value === newRecognizer
        newRecognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                if (currentSession()) phase = VoicePhase.Listening
            }
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {
                if (!currentSession() || !rmsdB.isFinite()) return
                rmsSeen.value = true
                // The system reports RMS in dB, empirically about [-2, 10] with
                // silence near the floor. Normalize and clamp to 0..1, then smooth
                // asymmetrically: rise quickly so onset reads, fall slowly so the
                // bars glide down instead of stuttering with each sample.
                val raw = ((rmsdB + 2f) / 12f).coerceIn(0f, 1f)
                val prev = rmsLevel.value
                rmsLevel.value =
                    if (raw > prev) prev + (raw - prev) * 0.5f
                    else prev + (raw - prev) * 0.12f
            }
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {
                if (currentSession() && phase == VoicePhase.Listening) phase = VoicePhase.Processing
            }
            override fun onError(error: Int) {
                if (!currentSession()) return
                releaseRecognizer()
                phase = when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                        VoicePhase.NoSpeech
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> VoicePhase.Denied
                    else -> VoicePhase.Error
                }
            }
            override fun onResults(results: Bundle?) {
                if (!currentSession()) return
                releaseRecognizer()
                val text = results
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()
                    .orEmpty()
                if (text.isBlank()) {
                    phase = VoicePhase.NoSpeech
                } else {
                    finalTranscript = text
                    transcript = text
                    phase = VoicePhase.Result
                    // Read-back is a separate explicit action, not an
                    // automatic consequence of opening the microphone.
                }
            }
            override fun onPartialResults(partialResults: Bundle?) {
                if (!currentSession()) return
                // Partials arrive at phrase rate from the system service — direct
                // application is cheap and keeps the transcript genuinely live.
                partialResults
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()
                    ?.takeIf { it.isNotBlank() }
                    ?.let { transcript = it }
            }
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        }
        recognizer.value = newRecognizer
        transcript = ""
        finalTranscript = ""
        rmsLevel.value = 0f
        rmsSeen.value = false
        phase = VoicePhase.Processing
        runCatching { newRecognizer.startListening(intent) }.onFailure {
            releaseRecognizer()
            phase = VoicePhase.Error
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        micGranted = granted
        if (granted) beginListening() else phase = VoicePhase.Denied
    }

    fun requestOrBegin() {
        micGranted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        if (micGranted) beginListening()
        else permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
    }

    // Returning with permission already granted starts straight away; first
    // visit waits for one explicit tap so the permission ask never surprises.
    androidx.compose.runtime.LaunchedEffect(Unit) {
        if (micGranted && SpeechRecognizer.isRecognitionAvailable(context)) sessionTick = 1
    }
    androidx.compose.runtime.LaunchedEffect(sessionTick) {
        if (sessionTick > 0) beginListening()
    }

    fun toggleMute() {
        when (phase) {
            VoicePhase.Listening, VoicePhase.Processing -> {
                releaseRecognizer()
                phase = VoicePhase.Paused
            }
            VoicePhase.Paused, VoicePhase.Idle, VoicePhase.NoSpeech, VoicePhase.Error,
            VoicePhase.Result, VoicePhase.Denied, VoicePhase.Unavailable -> requestOrBegin()
        }
    }

    fun toggleSpeaker() {
        if (speakerOn) {
            speakerOn = false
            playbackActive = false
            tts.stop()
        } else if (phase == VoicePhase.Result && ttsReady && finalTranscript.isNotBlank()) {
            speakerOn = tts.speak(finalTranscript, "voice-result") == android.speech.tts.TextToSpeech.SUCCESS
        }
    }

    val statusLine = when (phase) {
        VoicePhase.Idle -> "Tap the mic and speak"
        VoicePhase.Listening -> "Listening…"
        VoicePhase.Processing -> if (transcript.isBlank()) "Starting the mic…" else "Processing…"
        VoicePhase.Result -> "Got it"
        VoicePhase.Paused -> "Paused"
        VoicePhase.Denied -> "Microphone permission is off, allow it to speak"
        VoicePhase.Unavailable -> "Speech recognition isn't available on this device"
        VoicePhase.NoSpeech -> "Didn't catch that, tap the mic and try again"
        VoicePhase.Error -> "That didn't come through, tap the mic and try again"
    }

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            // No opaque appBackground: the global ReferenceBackdrop is the
            // surface here too, so voice mode belongs to the same product.
            // Voice mode is a full-bleed custom canvas (no GsScreenScaffold),
            // so it carries its own system-bar insets: safeDrawing covers the
            // status bar, gesture bar and display cutout around the 24dp rhythm.
            .safeDrawingPadding(),
        contentAlignment = Alignment.TopCenter
    ) {
        val compactHeight = maxHeight < 480.dp
        val padding = if (maxWidth < 320.dp || compactHeight) 8.dp else GsMotion.spaceL
        val controlSize = if (maxWidth < 320.dp) 48 else 64
        val ringDiameter = minOf(224.dp, (maxWidth - padding * 2).coerceAtLeast(0.dp),
            if (compactHeight) 112.dp else 224.dp).value.toInt()
        val voiceControls: @Composable () -> Unit = {
            // Controls
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(if (maxWidth < 320.dp) 4.dp else 24.dp, Alignment.CenterHorizontally),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                VoiceCircle(
                    diameter = controlSize,
                    icon = if (phase == VoicePhase.Listening || phase == VoicePhase.Processing)
                        GsIcons.Mic else GsIcons.MicOff,
                    container = GsTheme.colors.elevatedSurface,
                    tint = if (phase == VoicePhase.Listening) GsTheme.colors.textPrimary else GsTheme.colors.textSecondary,
                    contentDescription = if (phase == VoicePhase.Listening || phase == VoicePhase.Processing) "Pause listening" else "Start listening"
                ) {
                    toggleMute()
                }
                VoiceCircle(
                    diameter = controlSize,
                    icon = GsIcons.PhoneOff,
                    container = GsTheme.colors.error.copy(alpha = 0.18f),
                    tint = GsTheme.colors.error,
                    contentDescription = "End voice session"
                ) {
                    onBack()
                }
                VoiceCircle(
                    diameter = controlSize,
                    icon = if (speakerOn) GsIcons.Volume2 else GsIcons.VolumeX,
                    container = GsTheme.colors.elevatedSurface,
                    tint = if (speakerOn) GsTheme.colors.textPrimary else GsTheme.colors.textSecondary,
                    contentDescription = if (speakerOn) "Stop reading aloud" else "Read result aloud",
                    enabled = ttsReady && phase == VoicePhase.Result && finalTranscript.isNotBlank()
                ) {
                    toggleSpeaker()
                }
            }

        }
        Column(
            modifier = Modifier
                .widthIn(max = 680.dp).fillMaxSize()
                .padding(padding)
                .then(if (compactHeight) Modifier.verticalScroll(rememberScrollState()) else Modifier)
        ) {
            // Close — top start, the same bare chevron/cross the reference uses.
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically
            ) {
                RefIconButton(
                    icon = GsIcons.X,
                    label = "Close voice mode",
                    onClick = onBack,
                    tint = GsTheme.colors.textPrimary
                )
                Spacer(Modifier.weight(1f))
                TextButton(
                    modifier = Modifier.heightIn(min = 48.dp)
                        .gsGlass(GsGlassRole.CompactControl, CircleShape),
                    onClick = {
                    // Position owns a different stereo capture. Release the
                    // recognizer and playback before navigating, never open two mics.
                    releaseRecognizer()
                    phase = VoicePhase.Paused
                    tts.stop()
                    speakerOn = false
                    playbackActive = false
                    onOpenPosition()
                }) {
                    Text("Position", color = GsTheme.colors.textPrimary)
                }
            }

            if (compactHeight) voiceControls()

            Column(
                modifier = Modifier.fillMaxWidth()
                    .then(if (compactHeight) Modifier else Modifier.weight(1f).verticalScroll(rememberScrollState()))
                    .padding(vertical = if (compactHeight) 4.dp else 12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
            GsVoiceRing(
                phase = if (playbackActive) RingPhase.Speaking else when (phase) {
                    VoicePhase.Listening -> RingPhase.Listening
                    VoicePhase.Processing -> RingPhase.Processing
                    else -> RingPhase.Idle
                },
                level = { if (phase == VoicePhase.Listening && !playbackActive && rmsSeen.value) rmsLevel.value else 0f },
                diameter = ringDiameter.coerceAtLeast(1),
                modifier = Modifier.align(Alignment.CenterHorizontally),
                label = "Voice ring"
            )

            Text(
                text = statusLine,
                style = MaterialTheme.typography.displaySmall,
                color = if (phase == VoicePhase.Denied || phase == VoicePhase.Unavailable ||
                    phase == VoicePhase.NoSpeech || phase == VoicePhase.Error)
                    GsTheme.colors.textSecondary else GsTheme.colors.textPrimary,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth()
            )

            // Permission recovery: after "Don't ask again" the runtime launcher
            // is a silent no-op forever. When the system can still ask (rationale
            // available) we re-launch it; once it can't, the honest path is the
            // app's own Settings page where the toggle actually lives.
            if (phase == VoicePhase.Denied) {
                Spacer(modifier = Modifier.height(GsMotion.spaceS))
                val activity = context as? android.app.Activity
                val canAskAgain = activity != null && runCatching {
                    ActivityCompat.shouldShowRequestPermissionRationale(
                        activity,
                        Manifest.permission.RECORD_AUDIO
                    )
                }.getOrDefault(false)
                val openAppSettings: () -> Unit = {
                    runCatching {
                        context.startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", context.packageName, null)
                            )
                        )
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center
                ) {
                    if (canAskAgain) {
                        GsChip(
                            text = "Allow microphone",
                            selected = false,
                            onClick = { permissionLauncher.launch(Manifest.permission.RECORD_AUDIO) }
                        )
                    } else {
                        GsChip(text = "Open Settings", selected = false, onClick = openAppSettings)
                    }
                }
            }

            Spacer(modifier = Modifier.height(GsMotion.spaceL))

            // Transcript — the real words (partial while speaking, final after).
            Surface(
                color = Color.Transparent,
                shape = RoundedCornerShape(GsMotion.radiusCard),
                modifier = Modifier.fillMaxWidth().gsGlass(GsGlassRole.CardLight, RoundedCornerShape(GsMotion.radiusCard))
            ) {
                Column(
                    modifier = Modifier.padding(GsMotion.spaceM),
                    verticalArrangement = Arrangement.spacedBy(GsMotion.spaceS)
                ) {
                    Text(
                        text = if (transcript.isBlank()) "Your words will appear here."
                        else transcript,
                        style = MaterialTheme.typography.bodyMedium,
                        color = if (transcript.isBlank()) GsTheme.colors.textSecondary else GsTheme.colors.textPrimary
                    )
                    if (phase == VoicePhase.Result) {
                        FlowRow(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(
                                GsMotion.spaceS, Alignment.CenterHorizontally
                            ),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            GsChip(
                                text = "Send to chat",
                                selected = true,
                                onClick = {
                                    // The recognizer is done with the mic before
                                    // the hand-off — close the session cleanly.
                                    GsHaptics.longPress(haptics)
                                    releaseRecognizer()
                                    tts.stop()
                                    playbackActive = false
                                    onSendToChat(finalTranscript)
                                }
                            )
                            GsChip(
                                text = "Copy",
                                selected = false,
                                onClick = {
                                    clipboard.setText(AnnotatedString(finalTranscript))
                                    GsHaptics.press(view)
                                    Toast.makeText(context, "Copied", Toast.LENGTH_SHORT).show()
                                }
                            )
                            GsChip(
                                text = "Try again",
                                selected = false,
                                onClick = {
                                    GsHaptics.longPress(haptics)
                                    sessionTick++
                                }
                            )
                        }
                    }
                }
            }

            }

            if (!compactHeight) voiceControls()

            Spacer(modifier = Modifier.height(GsMotion.spaceM))

            Text(
                text = "System speech recognition · ${java.util.Locale.getDefault().displayLanguage}",
                style = MaterialTheme.typography.labelMedium,
                color = GsTheme.colors.textSecondary,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth()
            )

            Spacer(modifier = Modifier.height(GsMotion.spaceS))
        }
    }
}

@Composable
private fun VoiceCircle(
    icon: ImageVector,
    container: Color,
    tint: Color,
    contentDescription: String,
    diameter: Int = 64,
    enabled: Boolean = true,
    onClick: () -> Unit
) {
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = CircleShape,
        color = if (container == GsTheme.colors.elevatedSurface) Color.Transparent else container,
        modifier = Modifier.size(diameter.dp).then(if (enabled) Modifier.kineticPress() else Modifier)
            .then(
                if (container == GsTheme.colors.elevatedSurface)
                    Modifier.gsGlass(GsGlassRole.CompactControl, CircleShape)
                else Modifier.argentComponentBorder(CircleShape, GsTheme.colors.glassBorder)
            )
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(
                imageVector = icon,
                contentDescription = contentDescription,
                tint = tint,
                modifier = Modifier.size(26.dp)
            )
        }
    }
}
