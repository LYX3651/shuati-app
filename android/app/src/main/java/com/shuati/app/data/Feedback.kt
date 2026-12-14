package com.shuati.app.data

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.sin

/** 合成音效 + 触感反馈 */
object Feedback {
    private enum class Fx { TAP, SELECT, CORRECT, WRONG, COMPLETE, FAVORITE, SWIPE }

    private var pool: SoundPool? = null
    private val ids = mutableMapOf<Fx, Int>()
    private var vibrator: Vibrator? = null

    fun init(context: Context) {
        if (pool != null) return
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val p = SoundPool.Builder().setMaxStreams(4).setAudioAttributes(attrs).build()
        pool = p
        val dir = File(context.cacheDir, "sfx").apply { mkdirs() }
        for (fx in Fx.values()) {
            val f = File(dir, "${fx.name.lowercase()}.wav")
            runCatching {
                f.writeBytes(synth(fx))
                ids[fx] = p.load(f.absolutePath, 1)
            }
        }
        vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun play(fx: Fx) {
        if (!Settings.soundEnabled) return
        val id = ids[fx] ?: return
        pool?.play(id, 0.9f, 0.9f, 1, 0, 1f)
    }

    private fun vibrate(kind: Int) {
        if (!Settings.hapticsEnabled) return
        val v = vibrator ?: return
        runCatching {
            if (Build.VERSION.SDK_INT >= 29) {
                val effect = when (kind) {
                    0 -> VibrationEffect.EFFECT_TICK
                    1 -> VibrationEffect.EFFECT_CLICK
                    2 -> VibrationEffect.EFFECT_DOUBLE_CLICK
                    else -> VibrationEffect.EFFECT_HEAVY_CLICK
                }
                v.vibrate(VibrationEffect.createPredefined(effect))
            } else if (Build.VERSION.SDK_INT >= 26) {
                val ms = longArrayOf(10, 20, 30, 60)[kind.coerceIn(0, 3)]
                v.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(longArrayOf(10, 20, 30, 60)[kind.coerceIn(0, 3)])
            }
        }
    }

    fun tap() { play(Fx.TAP); vibrate(0) }
    fun select() { play(Fx.SELECT); vibrate(0) }
    fun correct() { play(Fx.CORRECT); vibrate(2) }
    fun wrong() { play(Fx.WRONG); vibrate(3) }
    fun complete() { play(Fx.COMPLETE); vibrate(2) }
    fun favorite() { play(Fx.FAVORITE); vibrate(1) }
    fun swipe() { play(Fx.SWIPE); vibrate(0) }

    // region 合成

    private class Note(val freq: Double, val start: Double, val dur: Double, val amp: Double, val endFreq: Double? = null)

    private fun synth(fx: Fx): ByteArray = when (fx) {
        Fx.TAP -> render(listOf(Note(1400.0, 0.0, 0.035, 0.25, 900.0)), 0.05, 0.1)
        Fx.SELECT -> render(listOf(Note(880.0, 0.0, 0.06, 0.25, 1100.0)), 0.08, 0.2)
        Fx.CORRECT -> render(listOf(Note(1046.5, 0.0, 0.22, 0.35), Note(1568.0, 0.09, 0.45, 0.35)), 0.6, 0.25)
        Fx.WRONG -> render(listOf(Note(311.1, 0.0, 0.16, 0.38, 290.0), Note(233.1, 0.13, 0.3, 0.38, 210.0)), 0.48, 0.45)
        Fx.COMPLETE -> render(
            listOf(
                Note(523.25, 0.0, 0.3, 0.3), Note(659.25, 0.1, 0.3, 0.3), Note(783.99, 0.2, 0.3, 0.3),
                Note(1046.5, 0.3, 0.7, 0.35), Note(1318.5, 0.3, 0.7, 0.2)
            ), 1.1, 0.2
        )
        Fx.FAVORITE -> render(listOf(Note(1318.5, 0.0, 0.12, 0.25), Note(1760.0, 0.06, 0.25, 0.25)), 0.35, 0.15)
        Fx.SWIPE -> render(listOf(Note(600.0, 0.0, 0.09, 0.12, 1200.0)), 0.1, 0.0)
    }

    private fun render(notes: List<Note>, length: Double, harmonic: Double): ByteArray {
        val sr = 44100
        val count = (length * sr).toInt()
        val s = DoubleArray(count)
        for (n in notes) {
            val start = (n.start * sr).toInt()
            val len = (n.dur * sr).toInt()
            var phase = 0.0
            for (i in 0 until len) {
                val idx = start + i
                if (idx >= count) break
                val t = i.toDouble() / sr
                val p = i.toDouble() / len.coerceAtLeast(1)
                val f = if (n.endFreq != null) n.freq + (n.endFreq - n.freq) * p else n.freq
                phase += 2 * PI * f / sr
                val env = min(1.0, t / 0.006) * exp(-4.5 * p)
                val v = sin(phase) + harmonic * sin(2 * phase) + harmonic * 0.4 * sin(3 * phase)
                s[idx] += v * env * n.amp
            }
        }
        val peak = s.maxOfOrNull { abs(it) } ?: 1.0
        val scale = if (peak > 0.95) 0.95 / peak else 1.0
        val pcm = ByteArray(count * 2)
        for (i in 0 until count) {
            val v = (s[i] * scale).coerceIn(-1.0, 1.0) * 32000
            val x = v.toInt()
            pcm[i * 2] = (x and 0xFF).toByte()
            pcm[i * 2 + 1] = ((x shr 8) and 0xFF).toByte()
        }
        val out = ByteArrayOutputStream()
        fun w32(v: Int) { out.write(v and 0xFF); out.write((v shr 8) and 0xFF); out.write((v shr 16) and 0xFF); out.write((v shr 24) and 0xFF) }
        fun w16(v: Int) { out.write(v and 0xFF); out.write((v shr 8) and 0xFF) }
        out.write("RIFF".toByteArray()); w32(36 + pcm.size); out.write("WAVE".toByteArray())
        out.write("fmt ".toByteArray()); w32(16); w16(1); w16(1); w32(sr); w32(sr * 2); w16(2); w16(16)
        out.write("data".toByteArray()); w32(pcm.size); out.write(pcm)
        return out.toByteArray()
    }

    // endregion
}
