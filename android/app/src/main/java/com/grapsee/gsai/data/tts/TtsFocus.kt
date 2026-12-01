package com.grapsee.gsai.data.tts

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import com.grapsee.gsai.data.SettingsStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/** Shared truthful state used to suspend microphone distance reads during app TTS. */
object VoicePlaybackState {
    private val lock = Any()
    private val activePlayers = ConcurrentHashMap.newKeySet<String>()
    private val mutableIsSpeaking = MutableStateFlow(false)
    val isSpeaking = mutableIsSpeaking.asStateFlow()

    internal fun started(id: String) = synchronized(lock) {
        activePlayers.add(id)
        mutableIsSpeaking.value = activePlayers.isNotEmpty()
    }

    internal fun stopped(id: String) = synchronized(lock) {
        activePlayers.remove(id)
        mutableIsSpeaking.value = activePlayers.isNotEmpty()
    }
}

/**
 * Read-aloud with audio-focus discipline. Every TextToSpeech instance in the
 * app (chat read-aloud, voice-mode read-back) goes through this wrapper so a
 * spoken answer never blasts over the user's music:
 *
 *  - an [AudioFocusRequest] is built once with AUDIOFOCUS_GAIN and
 *    USAGE_MEDIA + CONTENT_TYPE_SPEECH (minSdk 26 → no deprecated shim needed);
 *  - focus is requested before every [speak] — a denial returns ERROR instead
 *    of playing over the current audio owner;
 *  - focus is abandoned on [stop]/[shutdown]/[abandonFocus] and whenever an
 *    utterance completes;
 *  - AUDIOFOCUS_LOSS (and LOSS_TRANSIENT — TTS cannot pause mid-utterance, so
 *    the honest move is to stop) tears playback down through the engine and
 *    notifies the screen via [onStoppedByFocusLoss] so its speaking state
 *    stays truthful.
 *
 * TTS lifecycle ownership stays with the caller (create in remember, dispose
 * via [shutdown] in a DisposableEffect).
 */
class TtsFocus(
    context: Context,
    private val onReady: (Boolean) -> Unit = {},
    private val onStoppedByFocusLoss: () -> Unit = {}
) {
    private val playbackId = UUID.randomUUID().toString()
    private val playbackLock = Any()
    private var activeUtteranceId: String? = null
    private var utteranceGeneration = 0L
    private var closed = false

    val engine: TextToSpeech =
        TextToSpeech(context) { status -> onReady(status == TextToSpeech.SUCCESS) }

    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private val focusListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        when (focusChange) {
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                val hadPlayback = synchronized(playbackLock) {
                    val active = activeUtteranceId != null
                    activeUtteranceId = null
                    runCatching { engine.stop() }
                    releaseFocusLocked()
                    active
                }
                if (hadPlayback) onStoppedByFocusLoss()
            }
            else -> Unit
        }
    }

    private val focusRequest: AudioFocusRequest =
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setOnAudioFocusChangeListener(focusListener)
            .build()

    init {
        // Screens may install their own listener for UI state, but settings and
        // other callers still get accurate shared playback state by default.
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) = Unit
            override fun onDone(utteranceId: String?) { finishUtterance(utteranceId) }
            override fun onStop(utteranceId: String?, interrupted: Boolean) { finishUtterance(utteranceId) }
            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) { finishUtterance(utteranceId) }
        })
    }

    private fun requestFocus(): Boolean =
        runCatching { audioManager.requestAudioFocus(focusRequest) }
            .getOrDefault(AudioManager.AUDIOFOCUS_REQUEST_FAILED) ==
            AudioManager.AUDIOFOCUS_REQUEST_GRANTED

    /** Finish only the currently active utterance; stale QUEUE_FLUSH callbacks are ignored. */
    fun finishUtterance(utteranceId: String?): Boolean = synchronized(playbackLock) {
        if (utteranceId == null || utteranceId != activeUtteranceId) return@synchronized false
        activeUtteranceId = null
        releaseFocusLocked()
        true
    }

    fun hasActiveUtterance(): Boolean = synchronized(playbackLock) { activeUtteranceId != null }

    fun isActiveUtterance(utteranceId: String?): Boolean = synchronized(playbackLock) {
        utteranceId != null && utteranceId == activeUtteranceId
    }

    /** Release the ear — called on stop/shutdown/focus loss. */
    fun abandonFocus() = synchronized(playbackLock) {
        activeUtteranceId = null
        releaseFocusLocked()
    }

    private fun releaseFocusLocked() {
        runCatching { audioManager.abandonAudioFocusRequest(focusRequest) }
        VoicePlaybackState.stopped(playbackId)
    }

    /**
     * Focus-gated QUEUE_FLUSH speak; returns TextToSpeech.SUCCESS/ERROR.
     *
     * The reader's delivery settings are applied HERE, not in the screen that
     * owns them: every read-aloud path in the app goes through this method, so
     * one write is enough for chat playback, voice-mode read-back and the
     * "Test voice" button on the Speech engine page.
     */
    fun speak(text: String, utteranceId: String): Int = synchronized(playbackLock) {
        if (closed || text.isBlank() || !requestFocus()) return@synchronized TextToSpeech.ERROR
        runCatching {
            engine.setSpeechRate(SettingsStore.ttsRate)
            engine.setPitch(SettingsStore.ttsPitch)
        }
        val previousUtteranceId = activeUtteranceId
        utteranceGeneration += 1
        val engineUtteranceId = "$utteranceId#$utteranceGeneration"
        activeUtteranceId = engineUtteranceId
        val result = runCatching {
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, engineUtteranceId)
        }.getOrDefault(TextToSpeech.ERROR)
        if (result == TextToSpeech.SUCCESS) {
            if (activeUtteranceId == engineUtteranceId) VoicePlaybackState.started(playbackId)
        } else if (activeUtteranceId == engineUtteranceId) {
            val stillSpeaking = runCatching { engine.isSpeaking }.getOrDefault(false)
            activeUtteranceId = previousUtteranceId.takeIf { stillSpeaking }
            if (activeUtteranceId == null) releaseFocusLocked()
        }
        result
    }

    fun stop() {
        synchronized(playbackLock) {
            runCatching { engine.stop() }
            activeUtteranceId = null
            releaseFocusLocked()
        }
    }

    fun shutdown() {
        synchronized(playbackLock) {
            if (closed) return
            closed = true
            runCatching { engine.stop() }
            activeUtteranceId = null
            releaseFocusLocked()
            runCatching { engine.shutdown() }
        }
    }
}
