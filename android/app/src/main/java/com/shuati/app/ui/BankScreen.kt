package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.FormatListNumbered
import androidx.compose.material.icons.rounded.GpsFixed
import androidx.compose.material.icons.rounded.HighlightOff
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Toc
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.Feedback
import com.shuati.app.data.QRef
import com.shuati.app.data.QuestionBank
import com.shuati.app.data.QuestionType
import com.shuati.app.data.QuizMode
import com.shuati.app.data.QuizStore

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun WrongOrderDialog(close: () -> Unit, start: (Boolean) -> Unit) {
    AlertDialog(onDismissRequest = close, title = { Text("要打乱选项顺序吗？") },
        text = { Text("题目都会乱序。打乱单选、多选的选项后，答错会显示原标号，方便对照解析。") },
        dismissButton = { TextButton({ close(); start(false) }) { Text("保留原顺序") } },
        confirmButton = { TextButton({ close(); start(true) }) { Text("打乱选项顺序") } })
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankScreen(bankId: String) {
    val nav = LocalNav.current
    val bank = QuizStore.bank(bankId)
    if (bank == null) {
        Column(Modifier.fillMaxSize()) {
            ScreenHeader("题库不存在", back = true)
        }
        return
    }
    var recite by rememberSaveable { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var showChapters by remember { mutableStateOf(false) }
    var hint by remember { mutableStateOf<String?>(null) }
    var confirmReset by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<String?>(null) }
    val s = QuizStore.stats(bankId)

    var askOrder by remember { mutableStateOf(false) }
    fun start(mode: QuizMode, shuffleOptions: Boolean = false) {
        Feedback.tap()
        val session = QuizStore.makeSession(bankId, mode, recite, shuffleOptions = shuffleOptions)
        if (session != null) {
            nav.push(Screen.Quiz(session))
        } else {
            hint = when (mode) {
                QuizMode.Wrong, QuizMode.RandomWrong -> "这个题库还没有错题，继续保持！"
                QuizMode.Favorites -> "还没有收藏题目，做题时点右上角星标即可收藏"
                else -> "没有可以练习的题目"
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(bank.title, back = true) {
            Box {
                CircleGlassButton(Icons.Rounded.MoreVert) { menu = true }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text("重命名") }, leadingIcon = { Icon(Icons.Rounded.Edit, null) },
                        onClick = { menu = false; renaming = bank.title })
                    DropdownMenuItem(text = { Text("重置做题进度") }, leadingIcon = { Icon(Icons.Rounded.Refresh, null) },
                        onClick = { menu = false; confirmReset = true })
                    DropdownMenuItem(text = { Text("删除题库", color = C.Wrong) }, leadingIcon = { Icon(Icons.Rounded.Delete, null, tint = C.Wrong) },
                        onClick = { menu = false; confirmDelete = true })
                }
            }
        }
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // 头部
            Column(Modifier.appear(0).fillMaxWidth().glass(30.dp).padding(18.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(96.dp), contentAlignment = Alignment.Center) {
                        Ring(s.progress, Modifier.fillMaxSize(), 11.dp)
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("${(s.progress * 100).toInt()}%", fontSize = 23.sp, fontWeight = FontWeight.Black)
                            Text("完成度", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                        }
                    }
                    Spacer(Modifier.width(18.dp))
                    Column(Modifier.weight(1f)) {
                        Text(bank.title, fontSize = 18.sp, fontWeight = FontWeight.Bold, maxLines = 2)
                        bank.subtitle?.let { Text(it, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), maxLines = 2) }
                        Text("共 ${bank.questions.size} 题", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                    }
                }
                Spacer(Modifier.height(14.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    StatPill("${s.answered}", "已做", Icons.Rounded.CheckCircle, C.Accent, Modifier.weight(1f))
                    StatPill("${(s.accuracy * 100).toInt()}%", "正确率", Icons.Rounded.GpsFixed, C.Correct, Modifier.weight(1f))
                    StatPill("${s.wrongBook}", "错题", Icons.Rounded.Cancel, C.Wrong, Modifier.weight(1f))
                }
            }

            // 背题模式
            Row(Modifier.appear(1).fillMaxWidth().glass(22.dp).padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Visibility, null, tint = C.Violet)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("背题模式", fontWeight = FontWeight.SemiBold)
                    Text("先看题目，点「查看答案」再显示答案和解析", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
                Switch(recite, { recite = it; Feedback.select() }, colors = SwitchDefaults.colors(checkedTrackColor = C.Violet))
            }

            // 练习模式
            val seq = QuizStore.sequenceIndex(bankId)
            val tiles = listOf(
                Tile(Icons.Rounded.FormatListNumbered, "顺序练习", if (seq > 0) "继续第 ${minOf(seq + 1, bank.questions.size)} 题" else "从第 1 题开始", C.Accent) { start(QuizMode.Sequential) },
                Tile(Icons.Rounded.Shuffle, "随机练习", "打乱顺序刷题", C.Pink) { start(QuizMode.Random) },
                Tile(Icons.Rounded.Toc, "章节练习", if (bank.chapters.isEmpty()) "无章节信息" else "${bank.chapters.size} 个章节", C.Cyan) {
                    if (bank.chapters.isEmpty()) { hint = "该题库没有章节信息" } else { showChapters = true }
                },
                Tile(Icons.Rounded.HighlightOff, "错题练习", "${s.wrongBook} 道错题", C.Wrong) { start(QuizMode.Wrong) },
                Tile(Icons.Rounded.Star, "收藏练习", "${s.favorites} 道收藏", C.Gold) { start(QuizMode.Favorites) },
                Tile(Icons.Rounded.RadioButtonUnchecked, "未做题目", "${s.total - s.answered} 道未做", C.Correct) {
                    Feedback.tap()
                    val refs = bank.questions.map { QRef(bankId, it.id) }.filter { QuizStore.record(it) == null }
                    val session = QuizStore.makeSession(bankId, QuizMode.Custom, recite, refs, "${bank.title} · 未做题目")
                    if (session != null) { nav.push(Screen.Quiz(session)) } else { hint = "太棒了，所有题目都做过了！" }
                }
            )
            tiles.chunked(2).forEachIndexed { row, pair ->
                Row(Modifier.appear(row + 2), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    pair.forEach { ModeTile(it, Modifier.weight(1f)) }
                }
            }

            MemoryLink(bankId)
            PrepLink(bankId)
            Row(
                Modifier.fillMaxWidth().bounceClick { if (s.wrongBook > 0) askOrder = true else start(QuizMode.RandomWrong) }
                    .glass(22.dp, C.Wrong.copy(alpha = 0.08f)).padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Icon(Icons.Rounded.Shuffle, contentDescription = null, tint = C.Wrong)
                Text("错题随机练习", Modifier.weight(1f), fontWeight = FontWeight.Bold)
                Text("${s.wrongBook} 题", fontSize = 14.sp)
            }

            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("题型专项练习", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold)
                Text("点选题型开始", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f))
            }
            val types = QuestionType.values().map { t -> t to bank.questions.count { it.type == t } }.filter { it.second > 0 }
            types.chunked(3).forEach { row -> Row(Modifier.appear(6), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEach { (t, n) ->
                    Column(
                        Modifier.weight(1f).bounceClick { start(QuizMode.ByType(t)) }.glass(20.dp).padding(vertical = 14.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        TypeBadge(t)
                        Spacer(Modifier.height(6.dp))
                        Text("$n 题", fontWeight = FontWeight.SemiBold)
                    }
                }
            } }
        }
    }

    if (askOrder) WrongOrderDialog({ askOrder = false }) { start(QuizMode.RandomWrong, it) }
    if (showChapters) {
        ModalBottomSheet(onDismissRequest = { showChapters = false }) {
            ChapterList(bank) { c ->
                showChapters = false
                start(QuizMode.Chapter(c))
            }
        }
    }
    hint?.let { h ->
        AlertDialog(onDismissRequest = { hint = null }, confirmButton = { TextButton({ hint = null }) { Text("好的") } }, text = { Text(h) })
    }
    if (confirmReset) {
        AlertDialog(
            onDismissRequest = { confirmReset = false },
            title = { Text("重置做题进度？") },
            text = { Text("将清空该题库的做题记录（错题本和收藏保留）") },
            confirmButton = { TextButton({ QuizStore.resetProgress(bankId); confirmReset = false }) { Text("重置", color = C.Wrong) } },
            dismissButton = { TextButton({ confirmReset = false }) { Text("取消") } }
        )
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("删除题库？") },
            text = { Text("删除后，相关错题、收藏也会被清除") },
            confirmButton = {
                TextButton({
                    confirmDelete = false
                    nav.pop()
                    QuizStore.deleteBank(bankId)
                }) { Text("删除", color = C.Wrong) }
            },
            dismissButton = { TextButton({ confirmDelete = false }) { Text("取消") } }
        )
    }
    renaming?.let { name ->
        AlertDialog(
            onDismissRequest = { renaming = null },
            title = { Text("重命名题库") },
            text = { OutlinedTextField(name, { renaming = it }, singleLine = true) },
            confirmButton = {
                TextButton({
                    if (name.isNotBlank()) QuizStore.renameBank(bankId, name.trim())
                    renaming = null
                }) { Text("保存") }
            },
            dismissButton = { TextButton({ renaming = null }) { Text("取消") } }
        )
    }
}

private class Tile(val icon: ImageVector, val title: String, val subtitle: String, val color: Color, val action: () -> Unit)

@Composable
private fun ModeTile(t: Tile, modifier: Modifier) {
    Column(modifier.bounceClick { t.action() }.glass(24.dp, t.color.copy(alpha = 0.08f)).padding(16.dp)) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(t.color.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
            Icon(t.icon, null, tint = t.color, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.height(10.dp))
        Text(t.title, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        Text(t.subtitle, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), maxLines = 1)
    }
}

@Composable
private fun ChapterList(bank: QuestionBank, onPick: (String) -> Unit) {
    LazyColumn(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
        item {
            Text("选择章节", fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp))
        }
        items(bank.chapters) { c ->
            val qs = bank.questions.filter { it.chapter == c }
            val done = qs.count { QuizStore.record(QRef(bank.id, it.id)) != null }
            Row(
                Modifier.fillMaxWidth().bounceClick { Feedback.tap(); onPick(c) }.padding(horizontal = 20.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(c, fontWeight = FontWeight.Medium)
                    Text("$done/${qs.size} 已完成", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
                Ring(if (qs.isEmpty()) 0f else done.toFloat() / qs.size, Modifier.size(28.dp), 4.dp)
            }
        }
    }
}
