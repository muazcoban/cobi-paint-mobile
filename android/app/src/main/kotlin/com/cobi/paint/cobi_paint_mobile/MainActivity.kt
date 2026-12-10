package com.cobi.paint.cobi_paint_mobile

import android.content.ContentValues
import android.content.Context
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import androidx.print.PrintHelper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * The grown-up exports Android's share sheet does not offer: saving a picture
 * to the gallery (MediaStore, no permission from Android 10) and printing it
 * through the system print dialog (PrintHelper). Both sit behind the parental
 * gate on the Dart side; iOS has both in its share sheet and no channel.
 */
class MainActivity : FlutterActivity() {
    private var wordSpeaker: WordSpeaker? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val speaker = WordSpeaker(applicationContext).also { wordSpeaker = it }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_CHANNEL).setMethodCallHandler { call, result ->
            val language = call.argument<String>("language") ?: "en-US"
            when (call.method) {
                "canSpeak" -> speaker.canSpeak(language) { result.success(it) }
                "speak" -> speaker.speak(call.argument<String>("text") ?: "", language) { result.success(it) }
                "stop" -> {
                    speaker.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "capabilities" -> result.success(
                    mapOf(
                        "gallery" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q),
                        "print" to PrintHelper.systemSupportsPrint(),
                    )
                )
                "saveToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "cobi_paint"
                    if (bytes == null) {
                        result.error("args", "bytes missing", null)
                        return@setMethodCallHandler
                    }
                    // Off the main thread: a page is up to a few megabytes.
                    Thread {
                        try {
                            val uri = saveToGallery(bytes, name)
                            runOnUiThread { result.success(uri) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("save", e.message, null) }
                        }
                    }.start()
                }
                "print" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "Cobi Paint"
                    if (bytes == null) {
                        result.error("args", "bytes missing", null)
                        return@setMethodCallHandler
                    }
                    try {
                        print(bytes, name)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("print", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Writes [bytes] as a PNG into Pictures/Cobi Paint and returns its gallery URI. */
    private fun saveToGallery(bytes: ByteArray, name: String): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw UnsupportedOperationException("saving to the gallery needs Android 10")
        }
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$name.png")
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Cobi Paint")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("the gallery refused the picture")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("the picture cannot be written")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return uri.toString()
    }

    /** Opens the system print dialog with the picture fitted to one page. */
    private fun print(bytes: ByteArray, name: String) {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IllegalArgumentException("not a picture")
        PrintHelper(this).apply {
            scaleMode = PrintHelper.SCALE_MODE_FIT
            colorMode = PrintHelper.COLOR_MODE_COLOR
        }.printBitmap(name, bitmap)
    }

    override fun onDestroy() {
        wordSpeaker?.shutdown()
        wordSpeaker = null
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "cobi.paint/export"
        const val SPEECH_CHANNEL = "cobi.paint/speech"
    }
}

/**
 * The word card's English word (lib/services/speech_service.dart), spoken by
 * the device's own TextToSpeech. Only an installed voice that needs no
 * network is used; without one the card shows the word and stays silent.
 * The engine starts on the first request, not with the app (the colouring
 * screen asks early, so it is up by the time a page is finished). An engine
 * that could not start, or did not say so within 10 s, is tried again on the
 * next request.
 */
private class WordSpeaker(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var ready = false
    private var starting = false
    private val waiting = mutableListOf<() -> Unit>()
    private val main = Handler(Looper.getMainLooper())

    /** Each start has its own number, so a late answer from an engine given up on is ignored. */
    private var attempt = 0

    /** Moves on with every stop, so a word still waiting for the engine is dropped. */
    private var speechTurn = 0

    fun canSpeak(language: String, answer: (Boolean) -> Unit) = whenReady {
        answer(offlineVoice(language) != null)
    }

    fun speak(text: String, language: String, answer: (Boolean) -> Unit) {
        val turn = speechTurn
        val asked = SystemClock.elapsedRealtime()
        whenReady { say(text, language, turn, asked, answer) }
    }

    private fun say(text: String, language: String, turn: Int, asked: Long, answer: (Boolean) -> Unit) {
        // A word asked for before a stop, or so long ago that the child has
        // moved on (the Dart side gave up after 3 s), is not said late.
        if (turn != speechTurn || SystemClock.elapsedRealtime() - asked > STALE_MS) {
            answer(false)
            return
        }
        val tts = engine
        val voice = offlineVoice(language)
        if (tts == null || voice == null || text.isBlank()) {
            answer(false)
            return
        }
        tts.setVoice(voice)
        // A little slower and brighter than the default, for a small child.
        tts.setSpeechRate(0.85f)
        tts.setPitch(1.1f)
        answer(tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, UTTERANCE) == TextToSpeech.SUCCESS)
    }

    fun stop() {
        speechTurn++
        if (ready) engine?.stop()
    }

    fun shutdown() {
        attempt++
        main.removeCallbacksAndMessages(null)
        engine?.shutdown()
        engine = null
        ready = false
        starting = false
    }

    private fun whenReady(action: () -> Unit) {
        if (ready) {
            action()
            return
        }
        waiting.add(action)
        if (starting) return
        starting = true
        val thisAttempt = ++attempt
        val created = try {
            TextToSpeech(context) { status -> started(thisAttempt, status) }
        } catch (e: Exception) {
            null
        }
        when {
            created == null -> started(thisAttempt, TextToSpeech.ERROR)
            // An engine that cannot bind says so from inside the constructor.
            !starting -> created.shutdown()
            else -> {
                engine = created
                // An engine that binds but never says it is ready is given up on.
                main.postDelayed({ started(thisAttempt, TextToSpeech.ERROR) }, START_TIMEOUT_MS)
            }
        }
    }

    /** Called on the main thread once the engine is up (or could not start). */
    private fun started(thisAttempt: Int, status: Int) {
        if (thisAttempt != attempt || !starting) return
        main.removeCallbacksAndMessages(null)
        starting = false
        ready = status == TextToSpeech.SUCCESS && engine != null
        if (ready) {
            // Like the sound effects: a game sound that never takes audio focus.
            engine?.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
        }
        val actions = waiting.toList()
        waiting.clear()
        // Not ready: the waiting requests hear no, and the next one starts a new engine.
        actions.forEach { it() }
        if (!ready) {
            engine?.shutdown()
            engine = null
        }
    }

    /** An installed, offline voice for the language, the exact country first, then the best quality. */
    private fun offlineVoice(language: String): Voice? {
        if (!ready) return null
        val wanted = Locale.forLanguageTag(language)
        val voices: Set<Voice> = try {
            engine?.voices
        } catch (e: Exception) {
            null
        } ?: return null
        val usable = voices.filter { voice ->
            voice.locale.language == wanted.language &&
                !voice.isNetworkConnectionRequired &&
                !voice.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
        }
        return usable.sortedWith(
            compareByDescending<Voice> { it.locale.country == wanted.country }.thenByDescending { it.quality }
        ).firstOrNull()
    }

    private companion object {
        const val UTTERANCE = "cobi-word"
        const val STALE_MS = 3000L
        const val START_TIMEOUT_MS = 10_000L
    }
}
