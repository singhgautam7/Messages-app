package com.grs.sms.compose

import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import com.grs.sms.channel.compose.ComposeDictation
import com.grs.sms.channel.compose.ComposePlayer
import java.io.File
import kotlinx.coroutines.CompletableDeferred

/** The microphone, the speaker and Android's speech recogniser. Main thread only. */
class Audio(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var recording: File? = null
    private var since = 0L
    private var player: MediaPlayer? = null
    private var playing: String? = null
    private var recognizer: SpeechRecognizer? = null

    /** AMR, which every phone can play, and it stops by itself at [maxBytes]. */
    fun start(out: File, maxBytes: Int): Boolean {
        stopRecording(false)
        stopPlaying()
        @Suppress("DEPRECATION")
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(context) else MediaRecorder()
        return try {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.AMR_NB)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AMR_NB)
            r.setMaxFileSize(maxBytes.toLong())
            r.setOutputFile(out.path)
            r.prepare()
            r.start()
            recorder = r
            recording = out
            since = SystemClock.elapsedRealtime()
            true
        } catch (e: Exception) {
            r.release()
            false
        }
    }

    /** The file, or null when thrown away or shorter than a second. */
    fun stopRecording(keep: Boolean): File? {
        val r = recorder ?: return null
        recorder = null
        val long = SystemClock.elapsedRealtime() - since >= 1000
        // stop() fails when it already stopped at the size limit, or got no sound.
        runCatching { r.stop() }
        r.release()
        val file = recording?.takeIf { keep && long && it.length() > 6 }
        if (file == null) recording?.delete()
        recording = null
        return file
    }

    /** Starts [source], or pauses and resumes it. `part:<id>` is an attachment in Android's store. */
    fun play(source: String): ComposePlayer {
        val current = player
        if (current != null && playing == source) {
            if (current.isPlaying) current.pause() else current.start()
            return state()
        }
        stopPlaying()
        val p = MediaPlayer()
        try {
            val uri = if (source.startsWith("part:")) Uri.parse("content://mms/part/${source.substring(5).toLong()}") else Uri.fromFile(File(source))
            p.setDataSource(context, uri)
            p.prepare()
            p.start()
            player = p
            playing = source
        } catch (e: Exception) {
            p.release()
        }
        return state()
    }

    fun state(): ComposePlayer {
        val p = player ?: return ComposePlayer(0, 0, false)
        return ComposePlayer(p.currentPosition.toLong(), p.duration.toLong().coerceAtLeast(0), p.isPlaying)
    }

    fun stopPlaying() {
        player?.release()
        player = null
        playing = null
    }

    fun dictationKind(): ComposeDictation = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && SpeechRecognizer.isOnDeviceRecognitionAvailable(context) -> ComposeDictation.ON_DEVICE
        SpeechRecognizer.isRecognitionAvailable(context) -> ComposeDictation.SYSTEM
        else -> ComposeDictation.NONE
    }

    /** ponytail: the words arrive when the person stops, not while they speak. Partial results need an event. */
    suspend fun dictate(): String? {
        stopDictation()
        recognizer?.destroy()
        val kind = dictationKind()
        if (kind == ComposeDictation.NONE) return null
        val r = if (kind == ComposeDictation.ON_DEVICE && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } else {
            SpeechRecognizer.createSpeechRecognizer(context)
        }
        recognizer = r
        val heard = CompletableDeferred<String?>()
        r.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                heard.complete(results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.ifBlank { null })
            }
            override fun onError(error: Int) { heard.complete(null) }
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        r.startListening(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM),
        )
        return try {
            heard.await()
        } finally {
            r.destroy()
            if (recognizer === r) recognizer = null
        }
    }

    fun stopDictation() {
        recognizer?.stopListening()
    }
}
