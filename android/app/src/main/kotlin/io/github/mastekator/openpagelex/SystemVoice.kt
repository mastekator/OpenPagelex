package io.github.mastekator.openpagelex

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.icu.util.ULocale
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.Locale

/**
 * BCP 47 with the short codes of `languages.json`. Some engines use three letters and a variant of
 * their own, `eng_USA_f00`: ULocale knows the short codes, Locale does not and drops the country.
 */
internal fun voiceTag(locale: Locale): String =
    ULocale.forLocale(locale).toLanguageTag().substringBefore("-x-")

/** A recording that is not on the phone. The player reads it on other threads, also after [close]. */
private class Memory(data: ByteArray) : MediaDataSource() {
    @Volatile
    private var data: ByteArray? = data

    override fun getSize(): Long = data?.size?.toLong() ?: -1

    override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
        val data = data ?: return -1
        if (position >= data.size) return -1
        val count = minOf(size, data.size - position.toInt())
        data.copyInto(buffer, offset, position.toInt(), position.toInt() + count)
        return count
    }

    /** The player may be kept for a while after its end, the megabytes may not. */
    override fun close() {
        data = null
    }
}

/**
 * Reads words aloud with the voices of the phone and plays recorded ones, also without a speech
 * engine. Every phrase has a number, and the app gets "started" and "finished" with it, and "line"
 * for each line of a text.
 *
 * Also plays the short sounds of answers. They give way to words, and nobody waits for their end.
 */
class SystemVoice(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "openpagelex/speech")
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var engine: TextToSpeech? = null

    /** Takes the place of [engine] when the current phrase ends. */
    private var nextEngine: TextToSpeech? = null

    /** Of the newest engine: every phrase begins with it. */
    private var voices = emptyMap<String, Voice>()
    private var current: Int? = null

    /** How many lines of the current phrase the engine reads. */
    private var lineCount = 0
    private var player: MediaPlayer? = null
    private val sound = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    /** Null when the app wants no sounds of answers. */
    private var pool: SoundPool? = null
    private var sounds = emptyMap<String, Int>()

    /** Who waits for the sounds of [pool] to load. */
    private var preparing: MethodChannel.Result? = null

    /** The stream of the last sound. */
    private var ringing = 0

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
        pool?.release()
        pool = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "voices" -> connect(call.arguments as String, result)
            "speak" -> {
                result.success(null)
                speak(
                    call.argument("id")!!,
                    call.argument("lines")!!,
                    call.argument("voice")!!,
                    call.argument("isQuiet")!!,
                )
            }
            "play" -> {
                result.success(null)
                play(
                    call.argument("id")!!,
                    call.argument("path"),
                    call.argument("data"),
                    call.argument("isQuiet")!!,
                )
            }
            "prepareSounds" -> prepareSounds(call.arguments(), result)
            "playSound" -> {
                result.success(null)
                playSound(call.arguments()!!)
            }
            "hushSound" -> {
                result.success(null)
                hush(80)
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
                new.setAudioAttributes(sound)
                new.setOnUtteranceProgressListener(Progress())
                voices = new.voices.orEmpty().filterNotNull().associateBy { it.name }
                // Only asks which voice the engine would take: speak() always sets its own.
                new.setLanguage(Locale.forLanguageTag(language))
                nextEngine?.shutdown()
                nextEngine = new
                // A recording does not depend on the engine.
                if (current == null || player != null) changeEngine()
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

    private fun changeEngine() {
        val new = nextEngine ?: return
        nextEngine = null
        engine?.shutdown()
        engine = new
    }

    private fun speak(id: Int, lines: List<String>, voice: String, isQuiet: Boolean) {
        if (!begin(id, isQuiet)) return
        val engine = engine
        val found = voices[voice]
        lineCount = lines.size
        // The voice is set before every word: after a lost connection the engine forgets it, and
        // its default one may send the word to a server.
        if (engine == null ||
            found == null ||
            engine.setVoice(found) != TextToSpeech.SUCCESS ||
            lines.isEmpty() ||
            !lines.withIndex().all { (i, line) -> queue(engine, "$id/$i", line, isFirst = i == 0) }
        ) end("failed")
    }

    /** After a pause, unless it [isFirst]: lines of different people would sound as one. */
    private fun queue(engine: TextToSpeech, id: String, line: String, isFirst: Boolean): Boolean {
        if (isFirst) {
            return engine.speak(line, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.SUCCESS
        }
        return engine.playSilentUtterance(500, TextToSpeech.QUEUE_ADD, null) == TextToSpeech.SUCCESS &&
            engine.speak(line, TextToSpeech.QUEUE_ADD, null, id) == TextToSpeech.SUCCESS
    }

    /** Plays a file, or [data] when there was no space for one. */
    private fun play(id: Int, path: String?, data: ByteArray?, isQuiet: Boolean) {
        if (!begin(id, isQuiet)) return
        val new = MediaPlayer()
        player = new
        new.setAudioAttributes(sound)
        new.setOnCompletionListener { if (it == player) end("spoken") }
        new.setOnErrorListener { failed, what, _ ->
            // The first one says nothing about the file.
            if (failed == player) end(if (what == MediaPlayer.MEDIA_ERROR_SERVER_DIED) "failed" else "damaged")
            true
        }
        try {
            if (path != null) new.setDataSource(path) else new.setDataSource(Memory(data!!))
            new.prepare()
            new.start()
            channel.invokeMethod("started", listOf(id))
        } catch (_: IOException) {
            end("damaged")
        } catch (_: IllegalStateException) {
            end("failed")
        }
    }

    /** Loads the sounds, in place of the previous ones, and answers when they are ready. */
    private fun prepareSounds(assets: List<String>?, result: MethodChannel.Result) {
        hush(40)
        pool?.let { old -> main.postDelayed({ old.release() }, 50) }
        pool = null
        // A released pool never tells that it has loaded.
        prepared()
        if (assets.isNullOrEmpty()) return result.success(null)
        // The second stream is for the sound that is fading out.
        val new = SoundPool.Builder()
            .setMaxStreams(2)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()
        var left = assets.size
        new.setOnLoadCompleteListener { loaded, _, _ -> if (--left == 0 && loaded == pool) prepared() }
        val loader = FlutterInjector.instance().flutterLoader()
        try {
            sounds = assets.associateWith {
                context.assets.openFd(loader.getLookupKeyForAsset(it)).use { file -> new.load(file, 1) }
            }
            pool = new
            preparing = result
        } catch (e: IOException) {
            new.release()
            result.error("no_sounds", e.message, null)
        }
    }

    private fun prepared() {
        preparing?.success(null)
        preparing = null
    }

    /** The volume of media knows nothing of it. */
    private fun isSilentMode() = audio.ringerMode != AudioManager.RINGER_MODE_NORMAL

    private fun playSound(asset: String) {
        val pool = pool ?: return
        // The word is more important, and later the sound would be out of place.
        if (current != null || isSilentMode()) return
        hush(40)
        ringing = pool.play(sounds[asset] ?: return, 1f, 1f, 0, 0, 1f)
    }

    /** Fades out the sound that is heard now, if it has not ended. */
    private fun hush(millis: Long) {
        val pool = pool ?: return
        val stream = ringing
        ringing = 0
        if (stream == 0) return
        val steps = 8
        for (step in 1..steps) {
            main.postDelayed({
                val volume = 1 - step.toFloat() / steps
                pool.setVolume(stream, volume, volume)
                if (step == steps) pool.stop(stream)
            }, millis * step / steps)
        }
    }

    /**
     * Interrupts the previous phrase and takes the sound. One that [isQuiet] does not begin in the
     * silent mode.
     */
    // The new way to ask for audio focus needs Android 8.
    @Suppress("DEPRECATION")
    private fun begin(id: Int, isQuiet: Boolean): Boolean {
        silence()
        hush(80)
        current = id
        if (isQuiet && isSilentMode()) {
            // Also gives up the focus of the previous phrase.
            end("interrupted")
            return false
        }
        val focus = audio.requestAudioFocus(
            onFocus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        )
        if (focus == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return true
        end("failed")
        return false
    }

    private fun silence() {
        engine?.stop()
        changeEngine()
        player?.release()
        player = null
    }

    @Suppress("DEPRECATION")
    private fun end(result: String) {
        val id = current ?: return
        current = null
        silence()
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
        /** Gives the number of the line. A pause has no id. */
        private fun ifCurrent(id: String?, action: (line: Int) -> Unit) {
            val (phrase, line) = id?.split('/') ?: return
            main.post { if (phrase == current?.toString()) action(line.toInt()) }
        }

        override fun onStart(id: String?) = ifCurrent(id) { line ->
            if (line == 0) channel.invokeMethod("started", listOf(current))
            channel.invokeMethod("line", listOf(current, line))
        }

        override fun onDone(id: String?) = ifCurrent(id) { line -> if (line == lineCount - 1) end("spoken") }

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
