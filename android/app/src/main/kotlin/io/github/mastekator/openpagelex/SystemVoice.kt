package io.github.mastekator.openpagelex

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.icu.util.ULocale
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * BCP 47 with the short codes of `languages.json`. Some engines use three letters and a variant of
 * their own, `eng_USA_f00`: ULocale knows the short codes, Locale does not and drops the country.
 */
internal fun voiceTag(locale: Locale): String =
    ULocale.forLocale(locale).toLanguageTag().substringBefore("-x-")

/**
 * Reads words aloud with the voices of the phone. Every phrase has a number, and the app gets
 * "started" and "finished" with it.
 */
class SystemVoice(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "openpagelex/speech")
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var engine: TextToSpeech? = null
    private var voices = emptyMap<String, Voice>()
    private var current: Int? = null

    // The second one marks an alias of the Google engine, such as "en-US-language". It says it
    // needs no network, but the voice behind it may be the one on a server.
    private val notOffline = setOf(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED, "legacySetLanguageVoice")

    init {
        channel.setMethodCallHandler(::handle)
    }

    fun close() {
        channel.setMethodCallHandler(null)
        end("interrupted")
        engine?.shutdown()
        engine = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "voices" -> connect(call.arguments as String, result)
            "speak" -> {
                result.success(null)
                speak(call.argument("id")!!, call.argument("text")!!, call.argument("voice")!!)
            }
            "stop" -> {
                result.success(null)
                end("interrupted")
            }
            "openSettings" -> {
                result.success(null)
                openSettings()
            }
            else -> result.notImplemented()
        }
    }

    /** Connects again every time: the user may have chosen another engine. */
    private fun connect(language: String, result: MethodChannel.Result) {
        var created: TextToSpeech? = null
        created = TextToSpeech(context) { status ->
            // Without an engine the answer comes before the constructor returns.
            main.post {
                val new = created!!
                if (status != TextToSpeech.SUCCESS) {
                    new.shutdown()
                    return@post result.error("no_engine", null, null)
                }
                end("interrupted")
                engine?.shutdown()
                engine = new
                new.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                new.setOnUtteranceProgressListener(Progress())
                voices = new.voices.orEmpty().filterNotNull().associateBy { it.name }
                // Only asks which voice the engine would take: speak() always sets its own.
                new.setLanguage(Locale.forLanguageTag(language))
                result.success(
                    mapOf(
                        "voices" to voices.values.map {
                            mapOf(
                                "id" to it.name,
                                "language" to voiceTag(it.locale),
                                "quality" to it.quality,
                                "offline" to (!it.isNetworkConnectionRequired &&
                                    it.features.orEmpty().none(notOffline::contains)),
                            )
                        },
                        "preferred" to new.voice?.name,
                    )
                )
            }
        }
    }

    // The new way to ask for audio focus needs Android 8.
    @Suppress("DEPRECATION")
    private fun speak(id: Int, text: String, voice: String) {
        current = id
        val focus = audio.requestAudioFocus(
            onFocus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        )
        val engine = engine
        val found = voices[voice]
        // The voice is set before every word: after a lost connection the engine forgets it, and
        // its default one may send the word to a server.
        if (focus != AudioManager.AUDIOFOCUS_REQUEST_GRANTED ||
            engine == null ||
            found == null ||
            engine.setVoice(found) != TextToSpeech.SUCCESS ||
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "$id") != TextToSpeech.SUCCESS
        ) end("failed")
    }

    @Suppress("DEPRECATION")
    private fun end(result: String) {
        val id = current ?: return
        current = null
        engine?.stop()
        // Gives the music its volume back.
        audio.abandonAudioFocus(onFocus)
        channel.invokeMethod("finished", listOf(id, result))
    }

    /** A phone call or another player takes the sound. */
    private val onFocus = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
            end("interrupted")
        }
    }

    /** The engine calls it from its own threads. */
    private inner class Progress : UtteranceProgressListener() {
        private fun ifCurrent(id: String?, action: () -> Unit) {
            main.post { if (id == current?.toString()) action() }
        }

        override fun onStart(id: String?) = ifCurrent(id) { channel.invokeMethod("started", listOf(current)) }

        override fun onDone(id: String?) = ifCurrent(id) { end("spoken") }

        override fun onStop(id: String?, interrupted: Boolean) = ifCurrent(id) { end("interrupted") }

        @Deprecated("Still abstract")
        override fun onError(id: String?) = ifCurrent(id) { end("failed") }
    }

    private fun openSettings() {
        for (action in listOf("com.android.settings.TTS_SETTINGS", Settings.ACTION_SETTINGS)) {
            try {
                return context.startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
    }
}
