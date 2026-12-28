package io.github.mastekator.openpagelex

import android.content.Context
import android.media.AudioAttributes
import android.os.Build.VERSION.SDK_INT
import android.os.Build.VERSION_CODES
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/** Single short touches of the motor. When and how strong is decided by the app. */
class Haptics(private val context: Context, messenger: BinaryMessenger) {
    private val vibrator = context.getSystemService(Vibrator::class.java)

    init {
        MethodChannel(messenger, "openpagelex/haptics").setMethodCallHandler { call, result ->
            when (call.method) {
                "ability" -> result.success(ability())
                "touch" -> {
                    touch(call)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun ability() =
        when {
            !vibrator.hasVibrator() -> "none"
            SDK_INT >= VERSION_CODES.O && vibrator.hasAmplitudeControl() -> "strength"
            else -> "onOff"
        }

    /** Marked as a touch, so the phone is silent when touch feedback is off in its settings. */
    @Suppress("DEPRECATION")
    private fun touch(call: MethodCall) {
        val length = call.argument<Int>("length")!!.toLong()
        val strength = call.argument<Double>("strength")
        if (SDK_INT >= VERSION_CODES.TIRAMISU) {
            val usage = VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH)
            return vibrator.vibrate(effect(length, strength), usage)
        }
        // Before Android 13 not every phone checks the setting for the usage below.
        val isOn = Settings.System.getInt(context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1)
        if (isOn == 0) return
        val usage = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build()
        if (SDK_INT >= VERSION_CODES.O) {
            vibrator.vibrate(effect(length, strength), usage)
        } else {
            vibrator.vibrate(length, usage)
        }
    }

    @androidx.annotation.RequiresApi(VERSION_CODES.O)
    private fun effect(length: Long, strength: Double?) =
        VibrationEffect.createOneShot(
            length,
            strength?.let { (it * 255).roundToInt() } ?: VibrationEffect.DEFAULT_AMPLITUDE,
        )
}
