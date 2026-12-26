package com.shuati.app.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.DeleteSweep
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.HighlightOff
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.Feedback
import com.shuati.app.data.OptionState
import com.shuati.app.data.QRef
import com.shuati.app.data.QuestionType
import com.shuati.app.data.QuizMode
import com.shuati.app.data.QuizSession
import com.shuati.app.data.QuizStore

/** 错题本 / 收藏首页：按题库分开，点进某个题库再查看和练习 */
@Composable
fun QuestionListScreen(wrong: Boolean) {
    val nav = LocalNav.current
    val color = if (wrong) C.Wrong else C.Gold
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    val groups = if (wrong) QuizStore.wrongGroups else QuizStore.favoriteGroups
    val total = groups.sumOf { it.count }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(if (wrong) "错题本" else "收藏")
        LazyColumn(
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Row(Modifier.appear(0).fillMaxWidth().glass(30.dp, color.copy(alpha = 0.07f)).padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(60.dp).clip(CircleShape).background(color), contentAlignment = Alignment.Center) {
                        Icon(if (wrong) Icons.Rounded.HighlightOff else Icons.Rounded.Star, null, tint = Color.White, modifier = Modifier.size(32.dp))
                    }
                    Spacer(Modifier.width(16.dp))
                    Column(Modifier.weight(1f)) {
                        Text("$total", fontSize = 34.sp, fontWeight = FontWeight.Black)
                        Text(
                            if (total == 0) (if (wrong) "道错题待攻克" else "道收藏题目")
                            else (if (wrong) "道错题" else "道收藏") + "，分布在 ${groups.size} 个题库",
                            fontSize = 13.sp, color = dim
                        )
                    }
                }
            }
            if (groups.isEmpty()) {
                item {
                    Column(Modifier.appear(1).fillMaxWidth().glass(30.dp).padding(36.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(if (wrong) Icons.Rounded.CheckCircle else Icons.Rounded.StarBorder, null, tint = if (wrong) C.Correct else C.Gold, modifier = Modifier.size(52.dp))
                        Spacer(Modifier.height(10.dp))
                        Text(if (wrong) "暂无错题，继续保持！" else "还没有收藏题目", fontWeight = FontWeight.Bold)
                        Text(if (wrong) "做错的题目会自动出现在这里" else "做题时点击右上角的星标即可收藏", fontSize = 13.sp, color = dim)
                    }
                }
            }
            itemsIndexed(groups, key = { _, g -> g.bankId }) { i, g ->
                Row(
                    Modifier.animateItem().appear(i + 1).fillMaxWidth()
                        .bounceClick { Feedback.tap(); nav.push(Screen.BankList(g.bankId, wrong)) }
                        .glass(24.dp).padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(Modifier.size(46.dp).clip(RoundedCornerShape(14.dp)).background(color), contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.MenuBook, null, tint = Color.White, modifier = Modifier.size(24.dp))
                    }
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(g.title, fontWeight = FontWeight.Bold, fontSize = 16.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("${g.count} 道" + if (wrong) "错题" else "收藏", fontSize = 13.sp, color = dim)
                    }
                    Icon(Icons.Rounded.ChevronRight, null, tint = dim)
                }
            }
        }
    }
}

/** 某一个题库的错题 / 收藏 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun BankQuestionListScreen(bankId: String, wrong: Boolean) {
    val nav = LocalNav.current
    val color = if (wrong) C.Wrong else C.Gold
    val title = if (wrong) "错题本" else "收藏"
    var recite by rememberSaveable { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }
    var actionFor by remember { mutableStateOf<QRef?>(null) }
    val refs = if (wrong) QuizStore.wrongRefs(bankId) else QuizStore.favoriteRefs(bankId)

    var askOrder by remember { mutableStateOf(false) }
    fun start(shuffle: Boolean, shuffleOptions: Boolean = false) {
        if (refs.isEmpty()) return
        Feedback.tap()
        val list = if (shuffle) refs.shuffled() else refs
        val s = QuizSession(if (wrong) "错题练习" else "收藏练习", if (wrong && shuffle) QuizMode.RandomWrong else if (wrong) QuizMode.Wrong else QuizMode.Favorites, bankId, list, 0, recite, shuffleOptions)
        nav.push(Screen.Quiz(s))
    }

    if (askOrder) WrongOrderDialog({ askOrder = false }) { start(true, it) }
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(QuizStore.bank(bankId)?.title ?: title, back = true) {
            if (refs.isNotEmpty()) CircleGlassButton(Icons.Rounded.DeleteSweep, tint = C.Wrong) { confirmClear = true }
        }
        LazyColumn(
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Column(Modifier.appear(0).fillMaxWidth().glass(30.dp, color.copy(alpha = 0.07f)).padding(18.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(62.dp).clip(CircleShape).background(color), contentAlignment = Alignment.Center) {
                            Icon(if (wrong) Icons.Rounded.HighlightOff else Icons.Rounded.Star, null, tint = Color.White, modifier = Modifier.size(32.dp))
                        }
                        Spacer(Modifier.width(16.dp))
                        Column(Modifier.weight(1f)) {
                            Text("${refs.size}", fontSize = 34.sp, fontWeight = FontWeight.Black)
                            Text(if (wrong) "道错题待攻克" else "道收藏题目", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Visibility, null, tint = C.Violet, modifier = Modifier.size(18.dp))
                        Text(" 背题模式", fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                        Switch(recite, { recite = it }, colors = SwitchDefaults.colors(checkedTrackColor = C.Violet))
                    }
                    Spacer(Modifier.height(8.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        GlassButton("开始练习", Icons.Rounded.PlayArrow, Modifier.weight(1f), prominent = true, color = color, enabled = refs.isNotEmpty()) { start(false) }
                        GlassButton("乱序", Icons.Rounded.Shuffle, enabled = refs.isNotEmpty()) { if (wrong) askOrder = true else start(true) }
                    }
                }
            }
            if (refs.isEmpty()) {
                item {
                    Column(Modifier.appear(1).fillMaxWidth().glass(30.dp).padding(36.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(if (wrong) Icons.Rounded.CheckCircle else Icons.Rounded.StarBorder, null, tint = if (wrong) C.Correct else C.Gold, modifier = Modifier.size(52.dp))
                        Spacer(Modifier.height(10.dp))
                        Text(if (wrong) "暂无错题，继续保持！" else "还没有收藏题目", fontWeight = FontWeight.Bold)
                        Text(
                            if (wrong) "做错的题目会自动出现在这里" else "做题时点击右上角的星标即可收藏",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                        )
                        Text("长按题目可移除", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.4f))
                    }
                }
            }
            itemsIndexed(refs, key = { _, r -> r.key }) { i, ref ->
                val q = QuizStore.question(ref) ?: return@itemsIndexed
                Column(
                    Modifier.animateItem().appear(i + 1).fillMaxWidth()
                        .combinedClickable(onClick = { Feedback.tap(); nav.push(Screen.Detail(ref, wrong)) }, onLongClick = { Feedback.select(); actionFor = ref })
                        .glass(24.dp).padding(16.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TypeBadge(q.type)
                        Spacer(Modifier.width(8.dp))
                        Text(q.chapter ?: "", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), maxLines = 1, modifier = Modifier.weight(1f))
                        if (wrong) {
                            QuizStore.wrongEntry(ref)?.let { w ->
                                Icon(Icons.Rounded.Cancel, null, tint = C.Wrong, modifier = Modifier.size(14.dp))
                                Text(" ${w.wrongCount}", fontSize = 12.sp, color = C.Wrong, fontWeight = FontWeight.Bold)
                                if (w.streak > 0) {
                                    Spacer(Modifier.width(6.dp))
                                    Icon(Icons.Rounded.CheckCircle, null, tint = C.Correct, modifier = Modifier.size(14.dp))
                                    Text(" ${w.streak}", fontSize = 12.sp, color = C.Correct, fontWeight = FontWeight.Bold)
                                }
                            }
                        } else {
                            Icon(Icons.Rounded.Star, null, tint = C.Gold, modifier = Modifier.size(16.dp))
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    Text(q.stem, fontWeight = FontWeight.Medium, maxLines = 3, overflow = TextOverflow.Ellipsis, lineHeight = 22.sp)
                    Spacer(Modifier.height(8.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            if (q.type.isSubjective) "点开查看参考答案" else "正确答案：${q.answerDisplay}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                            color = if (q.type.isSubjective) MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f) else C.Correct
                        )
                        val last = QuizStore.wrongEntry(ref)?.lastSelected
                        if (wrong && !last.isNullOrEmpty()) {
                            Spacer(Modifier.width(10.dp))
                            Text("上次：${q.display(last)}", fontSize = 12.sp, color = C.Wrong, fontWeight = FontWeight.SemiBold)
                        }
                        Spacer(Modifier.weight(1f))
                        if (QuizStore.cachedAI(ref) != null) Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet, modifier = Modifier.size(16.dp))
                    }
                }
            }
        }
    }

    actionFor?.let { ref ->
        AlertDialog(
            onDismissRequest = { actionFor = null },
            title = { Text(if (wrong) "移出错题本？" else "取消收藏？") },
            confirmButton = {
                TextButton({
                    if (wrong) QuizStore.removeWrong(ref) else QuizStore.toggleFavorite(ref)
                    actionFor = null
                }) { Text("确定", color = C.Wrong) }
            },
            dismissButton = { TextButton({ actionFor = null }) { Text("取消") } }
        )
    }
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("确定清空该题库的$title？") },
            text = { Text("此操作不可撤销") },
            confirmButton = {
                TextButton({
                    if (wrong) QuizStore.clearWrong(bankId) else QuizStore.clearFavorites(bankId)
                    confirmClear = false
                }) { Text("清空", color = C.Wrong) }
            },
            dismissButton = { TextButton({ confirmClear = false }) { Text("取消") } }
        )
    }
}

@Composable
fun DetailScreen(ref: QRef, wrong: Boolean) {
    val nav = LocalNav.current
    val q = QuizStore.question(ref)
    if (q == null) {
        Column(Modifier.fillMaxSize()) { ScreenHeader("题目已不存在", back = true) }
        return
    }
    val mine = QuizStore.wrongEntry(ref)?.lastSelected?.takeIf { it.isNotEmpty() } ?: QuizStore.record(ref)?.selected ?: emptyList()
    val fav = QuizStore.isFavorite(ref)

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(if (wrong) "错题详情" else "收藏详情", back = true) {
            CircleGlassButton(if (fav) Icons.Rounded.Star else Icons.Rounded.StarBorder, tint = if (fav) C.Gold else null) {
                if (QuizStore.toggleFavorite(ref)) Feedback.favorite() else Feedback.tap()
            }
        }
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Column(Modifier.appear(0).fillMaxWidth().glass(28.dp).padding(20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TypeBadge(q.type)
                    q.chapter?.let { Text("  $it", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), maxLines = 1) }
                }
                Spacer(Modifier.height(12.dp))
                SelectionContainer { Text(q.stem, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, lineHeight = 29.sp) }
                QuizStore.imageFile(q, ref.bankId)?.let { f ->
                    val bmp = remember(f.path) { runCatching { BitmapFactory.decodeFile(f.path)?.asImageBitmap() }.getOrNull() }
                    if (bmp != null) {
                        Spacer(Modifier.height(12.dp))
                        Image(bmp, null, Modifier.fillMaxWidth().aspectRatio(bmp.width.toFloat() / bmp.height.coerceAtLeast(1)).clip(RoundedCornerShape(14.dp)), contentScale = ContentScale.Fit)
                    }
                }
            }
            q.options.forEach { o ->
                val st = when {
                    o.key in q.answer -> if (mine.isEmpty() || o.key in mine) OptionState.Correct else OptionState.Missed
                    o.key in mine -> OptionState.Wrong
                    else -> OptionState.Normal
                }
                OptionRow(o, st, q.type == QuestionType.judge) {}
            }
            if (q.type.isSubjective) ReferenceAnswerCard(q.referenceAnswer)
            else ResultBanner(if (mine.isEmpty()) null else q.isCorrect(mine), q.answerDisplay, if (mine.isEmpty()) null else q.display(mine))
            q.explanation?.takeIf { it.isNotBlank() }?.let { e ->
                Column(Modifier.fillMaxWidth().glass(24.dp).padding(18.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Lightbulb, null, tint = C.Gold)
                        Text(" 解析", fontWeight = FontWeight.Bold, color = C.Gold)
                    }
                    Spacer(Modifier.height(8.dp))
                    SelectionContainer { Text(e, fontSize = 15.sp, lineHeight = 24.sp) }
                }
            }
            QuizStore.cachedAI(ref)?.let { ai ->
                Column(Modifier.fillMaxWidth().glass(24.dp, C.Violet.copy(alpha = 0.06f)).padding(18.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet)
                        Text(" AI 讲解", fontWeight = FontWeight.Bold, color = C.Violet)
                    }
                    Spacer(Modifier.height(8.dp))
                    RichText(ai)
                }
            }
            GlassButton(
                if (QuizStore.cachedAI(ref) == null) "AI 深度讲解" else "继续追问 AI",
                Icons.Rounded.AutoAwesome, Modifier.fillMaxWidth(), prominent = true, color = C.Violet
            ) { Feedback.tap(); nav.push(Screen.Ai(q, ref, mine.ifEmpty { null })) }
            if (QuizStore.isWrong(ref)) {
                GlassButton("我已掌握，移出错题本", Icons.Rounded.CheckCircle, Modifier.fillMaxWidth()) {
                    Feedback.tap()
                    QuizStore.removeWrong(ref)
                    nav.pop()
                }
            }
        }
    }
}
