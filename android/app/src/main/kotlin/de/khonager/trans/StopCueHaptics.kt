package de.khonager.trans

import android.annotation.TargetApi
import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Foreground only. Background wake alarms use the notification channel. */
internal class StopCueHaptics(private val context: Context) : MethodChannel.MethodCallHandler {
    @Suppress("DEPRECATION")
    private val motor: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            val vibrator = motor
            when {
                call.method == "cancel" -> {
                    vibrator?.cancel()
                    result.success(null)
                }
                call.method != "play" -> result.notImplemented()
                vibrator == null || !vibrator.hasVibrator() -> result.success(null)
                else -> {
                    val times = call.argument<List<Int>>("pattern").orEmpty()
                    val levels = call.argument<List<Int>>("levels").orEmpty()
                    require(levels.size in 1..4 && levels.all { it in 1..255 })
                    require(times.size == levels.size * 2 && times.first() == 0)
                    require(times.drop(1).all { it in 1..1000 })
                    result.success(play(vibrator, times.map { it.toLong() }.toLongArray(), levels))
                }
            }
        } catch (_: RuntimeException) {
            // Missing motor, denied playback or vendor error. Let the OS alert.
            result.success(null)
        }
    }

    @Suppress("DEPRECATION")
    private fun play(vibrator: Vibrator, times: LongArray, levels: List<Int>): String {
        if (Build.VERSION.SDK_INT >= 36) {
            try {
                if (envelope(vibrator, times, levels)) return "envelope"
            } catch (_: IllegalArgumentException) {
                // Some drivers reject an otherwise valid envelope.
            } catch (_: UnsupportedOperationException) {
                // Try a conventional waveform on the same motor.
            }
        }
        if (Build.VERSION.SDK_INT >= 26) {
            if (vibrator.hasAmplitudeControl()) {
                val amplitudes = IntArray(times.size) { if (it % 2 == 0) 0 else levels[it / 2] }
                vibrator.vibrate(VibrationEffect.createWaveform(times, amplitudes, -1))
                return "amplitude"
            }
            vibrator.vibrate(VibrationEffect.createWaveform(times, -1))
        } else {
            vibrator.vibrate(times, -1)
        }
        return "timing"
    }

    @TargetApi(36)
    private fun envelope(vibrator: Vibrator, times: LongArray, levels: List<Int>): Boolean {
        if (!vibrator.areEnvelopeEffectsSupported()) return false
        val limits = vibrator.envelopeEffectInfo
        if (levels.size * 4 - 1 > limits.maxSize || times.sum() > limits.maxDurationMillis) {
            return false
        }
        val allowed = limits.minControlPointDurationMillis..limits.maxControlPointDurationMillis
        val edge = maxOf(20L, allowed.first)
        val shape = VibrationEffect.BasicEnvelopeBuilder().setInitialSharpness(0.6f)
        for ((i, level) in levels.withIndex()) {
            val gap = times[2 * i]
            val hold = times[2 * i + 1] - 2 * edge
            if (edge !in allowed || hold !in allowed || (i > 0 && gap !in allowed)) return false
            if (i > 0) shape.addControlPoint(0f, 0.6f, gap)
            val peak = level / 255f
            shape.addControlPoint(peak, 0.6f, edge)
                .addControlPoint(peak, 0.6f, hold)
                .addControlPoint(0f, 0.6f, edge)
        }
        vibrator.vibrate(shape.build())
        return true
    }
}
