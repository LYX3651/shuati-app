package com.shuati.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccessTime
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.QuestionType
import com.shuati.app.data.Settings
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

// region 主题

object C {
    val Accent = Color(0xFF666BFF)
    val Violet = Color(0xFF9E61FF)
    val Pink = Color(0xFFFF6BA8)
    val Cyan = Color(0xFF33C7F2)
    val Correct = Color(0xFF2ECC85)
    val Wrong = Color(0xFFFF5466)
    val Gold = Color(0xFFFFC233)
    val Hero = Brush.linearGradient(listOf(Accent, Violet, Pink))

    fun type(t: QuestionType) = when (t) {
        QuestionType.single -> Accent
        QuestionType.multiple -> Violet
        QuestionType.judge -> Cyan
        QuestionType.fill -> Color(0xFF29B39E)
        QuestionType.essay -> Color(0xFFF58538)
    }
}

@Composable
fun ShuatiTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val scheme = if (dark) darkColorScheme(
        primary = C.Accent, secondary = C.Violet, tertiary = C.Pink,
        background = Color(0xFF0E0B22), surface = Color(0xFF1A1636), onSurface = Color(0xFFF1EEFF)
    ) else lightColorScheme(
        primary = C.Accent, secondary = C.Violet, tertiary = C.Pink,
        background = Color(0xFFEEF0FF), surface = Color(0xFFF8F8FF), onSurface = Color(0xFF1B1A2E)
    )
    MaterialTheme(colorScheme = scheme, content = content)
}

// endregion

// region 背景与玻璃

@Composable
fun AuroraBackground(modifier: Modifier = Modifier) {
    if (Settings.animatedBackground) {
        val tr = rememberInfiniteTransition(label = "aurora")
        val t = tr.animateFloat(0f, (2 * PI).toFloat(), infiniteRepeatable(tween(24000, easing = LinearEasing)), label = "t")
        AuroraLayer(modifier) { t.value }
    } else {
        AuroraLayer(modifier) { 0.8f }
    }
}

@Composable
private fun AuroraLayer(modifier: Modifier, phase: () -> Float) {
    val dark = isSystemInDarkTheme()
    val base = if (dark) listOf(Color(0xFF0B0920), Color(0xFF1C0F3A), Color(0xFF0A1530))
    else listOf(Color(0xFFDCE3FF), Color(0xFFF0E2FF), Color(0xFFD8F2FF))
    val blobs = if (dark) listOf(C.Violet.copy(alpha = 0.45f), C.Pink.copy(alpha = 0.30f), C.Cyan.copy(alpha = 0.28f))
    else listOf(C.Violet.copy(alpha = 0.32f), C.Pink.copy(alpha = 0.30f), C.Cyan.copy(alpha = 0.30f))
    Canvas(modifier.fillMaxSize()) {
        val v = phase()
        drawRect(Brush.linearGradient(base, Offset.Zero, Offset(size.width, size.height)))
        val w = size.width
        val h = size.height
        blob(blobs[0], Offset(w * (0.25f + 0.2f * cos(v)), h * (0.2f + 0.1f * sin(2 * v))), w * 0.85f)
        blob(blobs[1], Offset(w * (0.8f + 0.15f * sin(v)), h * (0.55f + 0.15f * cos(v))), w * 0.8f)
        blob(blobs[2], Offset(w * (0.3f + 0.2f * sin(v + 1)), h * (0.9f + 0.08f * cos(2 * v))), w * 0.9f)
    }
}

private fun DrawScope.blob(c: Color, center: Offset, r: Float) {
    drawCircle(Brush.radialGradient(listOf(c, c.copy(alpha = 0f)), center, r), r, center)
}

/** 玻璃质感卡片修饰 */
@Composable
fun Modifier.glass(radius: Dp = 24.dp, tint: Color? = null): Modifier {
    val dark = isSystemInDarkTheme()
    val shape = RoundedCornerShape(radius)
    val top = if (dark) Color.White.copy(alpha = 0.13f) else Color.White.copy(alpha = 0.72f)
    val bottom = if (dark) Color.White.copy(alpha = 0.06f) else Color.White.copy(alpha = 0.46f)
    val edge = Brush.verticalGradient(
        listOf(Color.White.copy(alpha = if (dark) 0.30f else 0.95f), Color.White.copy(alpha = if (dark) 0.06f else 0.35f))
    )
    var m = this.clip(shape).background(Brush.verticalGradient(listOf(top, bottom)))
    if (tint != null) m = m.background(tint)
    return m.border(1.dp, edge, shape)
}

/** 按压缩放 + 点击 */
@Composable
fun Modifier.bounceClick(enabled: Boolean = true, scaleTo: Float = 0.96f, onClick: () -> Unit): Modifier {
    val src = remember { MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    val s by animateFloatAsState(if (pressed) scaleTo else 1f, spring(dampingRatio = 0.55f, stiffness = 700f), label = "press")
    return this
        .graphicsLayer { scaleX = s; scaleY = s }
        .clickable(interactionSource = src, indication = null, enabled = enabled, onClick = onClick)
}

@Composable
fun GlassButton(
    text: String,
    icon: ImageVector? = null,
    modifier: Modifier = Modifier,
    prominent: Boolean = false,
    color: Color = C.Accent,
    enabled: Boolean = true,
    onClick: () -> Unit
) {
    val bg = if (prominent) Modifier
        .clip(RoundedCornerShape(50))
        .background(Brush.linearGradient(listOf(color, color.copy(alpha = 0.75f))))
    else Modifier.glass(50.dp)
    Row(
        modifier
            .graphicsLayer { alpha = if (enabled) 1f else 0.45f }
            .bounceClick(enabled) { onClick() }
            .then(bg)
            .padding(horizontal = 18.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center
    ) {
        val fg = if (prominent) Color.White else MaterialTheme.colorScheme.onSurface
        if (icon != null) {
            Icon(icon, null, tint = fg, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, color = fg, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
    }
}

@Composable
fun CircleGlassButton(icon: ImageVector, modifier: Modifier = Modifier, tint: Color? = null, size: Dp = 44.dp, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        modifier
            .size(size)
            .graphicsLayer { alpha = if (enabled) 1f else 0.4f }
            .bounceClick(enabled, 0.88f) { onClick() }
            .glass(size / 2),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, null, tint = tint ?: MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(22.dp))
    }
}

// endregion

// region 进度

@Composable
fun Ring(progress: Float, modifier: Modifier = Modifier, stroke: Dp = 10.dp) {
    val p by animateFloatAsState(progress.coerceIn(0f, 1f), tween(1100), label = "ring")
    val track = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f)
    Canvas(modifier) {
        val sw = stroke.toPx()
        val inset = sw / 2
        val arcSize = Size(size.width - sw, size.height - sw)
        drawArc(track, 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(sw))
        rotate(-90f) {
            drawArc(
                Brush.sweepGradient(listOf(C.Cyan, C.Accent, C.Violet, C.Pink, C.Cyan)),
                0f, 360f * p.coerceAtLeast(0.002f), false, Offset(inset, inset), arcSize,
                style = Stroke(sw, cap = StrokeCap.Round)
            )
        }
    }
}

@Composable
fun GradientBar(progress: Float, modifier: Modifier = Modifier, height: Dp = 8.dp) {
    val p by animateFloatAsState(progress.coerceIn(0f, 1f), spring(dampingRatio = 0.8f, stiffness = 120f), label = "bar")
    val track = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f)
    Box(modifier.fillMaxWidth().height(height).clip(CircleShape).background(track)) {
        Box(Modifier.fillMaxWidth(p.coerceAtLeast(0.02f)).height(height).clip(CircleShape).background(C.Hero))
    }
}

@Composable
fun TypeBadge(t: QuestionType) {
    Text(
        t.title,
        color = Color.White,
        fontSize = 12.sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier
            .clip(CircleShape)
            .background(Brush.linearGradient(listOf(C.type(t), C.type(t).copy(alpha = 0.7f))))
            .padding(horizontal = 10.dp, vertical = 4.dp)
    )
}

@Composable
fun StatPill(value: String, label: String, icon: ImageVector, color: Color, modifier: Modifier = Modifier) {
    Column(
        modifier.glass(18.dp, color.copy(alpha = 0.10f)).padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = color, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(4.dp))
            Text(value, fontSize = 19.sp, fontWeight = FontWeight.Bold)
        }
        Text(label, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
    }
}

@Composable
fun DurationPill(minutes: Double, label: String, color: Color, modifier: Modifier = Modifier) {
    val display = if (minutes < 60) {
        "${minutes.toInt()}分"
    } else {
        "%.1fh".format(minutes / 60.0)
    }
    Column(
        modifier.glass(18.dp, color.copy(alpha = 0.10f)).padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.AccessTime, null, tint = color, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(4.dp))
            Text(display, fontSize = 19.sp, fontWeight = FontWeight.Bold)
        }
        Text(label, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
    }
}

// endregion

// region Markdown

@Composable
fun MarkdownText(text: String, modifier: Modifier = Modifier) {
    val onSurface = MaterialTheme.colorScheme.onSurface
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (raw in text.lines()) {
            val line = raw.trim()
            if (line.isEmpty()) continue
            when {
                line == "---" || line == "***" -> Box(Modifier.fillMaxWidth().height(1.dp).background(onSurface.copy(alpha = 0.1f)))
                line.startsWith("#") -> {
                    val level = line.takeWhile { it == '#' }.length
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp)) {
                        Box(Modifier.width(4.dp).height(18.dp).clip(CircleShape).background(C.Hero))
                        Spacer(Modifier.width(8.dp))
                        Text(inline(line.trimStart('#').trim()), fontWeight = FontWeight.Bold, fontSize = if (level <= 2) 19.sp else 17.sp)
                    }
                }
                line.startsWith("- ") || line.startsWith("* ") || line.startsWith("• ") -> Row {
                    Box(Modifier.padding(top = 9.dp).size(6.dp).clip(CircleShape).background(C.Violet))
                    Spacer(Modifier.width(8.dp))
                    Text(inline(line.substring(2)), fontSize = 15.sp, lineHeight = 23.sp)
                }
                else -> Text(inline(line), fontSize = 15.sp, lineHeight = 23.sp)
            }
        }
    }
}

private fun inline(s: String): AnnotatedString = buildAnnotatedString {
    var bold = false
    var i = 0
    while (i < s.length) {
        if (s.startsWith("**", i)) {
            bold = !bold
            i += 2
            continue
        }
        if (bold) withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(s[i]) } else append(s[i])
        i++
    }
}

// endregion

// region 粒子特效

private class Particle(val angle: Float, val speed: Float, val spin: Float, val w: Float, val h: Float, val color: Color, val shape: Int)

private val palette = listOf(C.Accent, C.Violet, C.Pink, C.Cyan, C.Gold, C.Correct)

@Composable
fun Confetti(trigger: Int, count: Int, originY: Float = 0.35f, durationMs: Int = 2200, modifier: Modifier = Modifier) {
    val progress = remember { Animatable(1f) }
    var parts by remember { mutableStateOf(emptyList<Particle>()) }
    LaunchedEffect(trigger) {
        if (trigger == 0) return@LaunchedEffect
        parts = List(count) {
            Particle(
                angle = (-PI + Random.nextDouble() * PI).toFloat() + (Random.nextFloat() - 0.5f) * 0.6f,
                speed = 700f + Random.nextFloat() * 1300f,
                spin = (Random.nextFloat() - 0.5f) * 1200f,
                w = 14f + Random.nextFloat() * 14f,
                h = 18f + Random.nextFloat() * 20f,
                color = palette.random(),
                shape = Random.nextInt(3)
            )
        }
        progress.snapTo(0f)
        progress.animateTo(1f, tween(durationMs, easing = LinearEasing))
    }
    Canvas(modifier.fillMaxSize()) {
        val p = progress.value
        if (p >= 1f) return@Canvas
        val t = p * durationMs / 1000f
        val ox = size.width / 2
        val oy = size.height * originY
        val alpha = 1f - p
        for (q in parts) {
            val drag = 1f - minOf(t, 1.2f) * 0.35f
            val x = ox + cos(q.angle) * q.speed * t * drag
            val y = oy + sin(q.angle) * q.speed * t * drag + 1500f * t * t
            translate(x, y) {
                rotate(q.spin * t, pivot = Offset.Zero) {
                    val c = q.color.copy(alpha = alpha)
                    when (q.shape) {
                        0 -> drawRect(c, Offset(-q.w / 2, -q.h / 2), Size(q.w, q.h))
                        1 -> drawCircle(c, q.w / 2, Offset.Zero)
                        else -> drawPath(star(q.w), c)
                    }
                }
            }
        }
    }
}

private fun star(size: Float): Path = Path().apply {
    val r = size / 1.3f
    for (i in 0 until 10) {
        val rad = if (i % 2 == 0) r else r * 0.45f
        val a = PI / 5 * i - PI / 2
        val x = (cos(a) * rad).toFloat()
        val y = (sin(a) * rad).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

// endregion
