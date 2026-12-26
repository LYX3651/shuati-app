package com.shuati.app.ui

import android.animation.ValueAnimator
import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private const val OPENING_NS = 750_000_000L
private val violetInk = Color(0xFF804FFC)

@Composable
fun OpeningAnimation() {
    var progress by remember { mutableFloatStateOf(0f) }
    val reduced = remember { Build.VERSION.SDK_INT >= 26 && !ValueAnimator.areAnimatorsEnabled() }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }
        while (progress < 1f) {
            progress = withFrameNanos { ((it - start).toDouble() / OPENING_NS).toFloat().coerceIn(0f, 1f) }
        }
    }
    if (progress < 1f) LaunchArtwork(progress, reduced)
}

@Composable
internal fun LaunchArtwork(progress: Float, reduced: Boolean = false) {
    fun phase(a: Float, b: Float): Float {
        val x = ((progress - a) / (b - a)).coerceIn(0f, 1f)
        return x * x * (3 - 2 * x)
    }
    val dark = isSystemInDarkTheme()
    val enter = if (reduced) 1f else phase(0f, .42f)
    val check = if (reduced) 1f else phase(.21f, .52f)
    val star = if (reduced) 1f else phase(.32f, .62f)
    val fade = phase(.73f, 1f)
    Box(Modifier.fillMaxSize().clearAndSetSemantics { }.graphicsLayer { alpha = 1f - fade }
        .background(if (dark) Color(0xFF0E0E26) else Color(0xFFF5F6FF)), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(Brush.radialGradient(listOf(Color(0x472B86FF), Color.Transparent), Offset.Zero, 540.dp.toPx()))
            drawRect(Brush.radialGradient(listOf(Color(0x36FF438C), Color.Transparent), Offset(size.width, size.height), 480.dp.toPx()))
            val center = Offset(size.width / 2, size.height / 2 - 40.dp.toPx())
            drawRect(Brush.radialGradient(listOf(violetInk.copy(alpha = .15f), Color.Transparent), center, 196.dp.toPx()))
            repeat(2) { i ->
                drawCircle(violetInk.copy(alpha = if (i == 0) .12f else .07f),
                    (106 + 33 * i).dp.toPx() * (.76f + .24f * enter), center,
                    style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))
            }
        }
        Box(Modifier.offset(y = (-40).dp).size(160.dp).graphicsLayer {
            scaleX = .8f + enter * .2f
            scaleY = scaleX
            rotationZ = -7 * (1 - enter)
            translationY = 12.dp.toPx() * (1 - enter)
        }, contentAlignment = Alignment.Center) {
            Canvas(Modifier.size(108.dp,120.dp).shadow(18.dp, RoundedCornerShape(27.dp))) {
                val round = CornerRadius(27.dp.toPx())
                drawRoundRect(Brush.linearGradient(listOf(Color(0xFF57A6FF), violetInk, Color(0xFFD966EF))), cornerRadius = round)
                drawRoundRect(Color.White.copy(alpha = .68f), cornerRadius = round,
                    style = androidx.compose.ui.graphics.drawscope.Stroke(2.dp.toPx()))
                repeat(3) { i ->
                    val reveal = if (reduced) 1f else phase(.04f + .06f * i, .33f + .06f * i)
                    drawRoundRect(Color.White.copy(alpha = (if (i == 1) 1f else .84f) * (.25f + .75f * reveal)),
                        Offset(16.dp.toPx(), (25.5f + 26 * i).dp.toPx()),
                        Size(76.dp.toPx() * (.4f + .6f * reveal), 17.dp.toPx()), CornerRadius(9.dp.toPx()))
                }
                drawCircle(Color(0xFF1CC78F).copy(alpha = check), 6.dp.toPx(), Offset(26.dp.toPx(), 60.dp.toPx()))
                drawRoundRect(violetInk.copy(alpha = check), Offset(37.dp.toPx(), 58.dp.toPx()),
                    Size(43.dp.toPx() * check, 4.dp.toPx()), CornerRadius(2.dp.toPx()))
                val a = Offset(23.dp.toPx(),60.dp.toPx())
                val b = Offset(25.dp.toPx(),62.dp.toPx())
                val c = Offset(29.dp.toPx(),57.5.dp.toPx())
                if (check > 0f) drawLine(Color.White, a, a + (b - a) * (check * 3).coerceAtMost(1f), 1.65.dp.toPx(), StrokeCap.Round)
                if (check > 1/3f) drawLine(Color.White, b, b + (c - b) * ((3 * check - 1) / 2), 1.65.dp.toPx(), StrokeCap.Round)
            }
            Icon(Icons.Rounded.Star, null, Modifier.offset(48.dp, (-53).dp).size(39.dp).graphicsLayer {
                rotationZ = -28 + 40 * star
                scaleX = star
                scaleY = star
            }, tint = Color(0xFFFFC938))
        }
        Text("刷题", Modifier.offset(y = (144 - 12 * enter).dp).graphicsLayer { alpha = enter },
            color = if (dark) Color.White else Color(0xFF24214A), fontSize = 30.sp, fontWeight = FontWeight.Black, letterSpacing = 4.sp)
    }
}
