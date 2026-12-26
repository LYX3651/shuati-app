package com.shuati.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Error
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.HighlightOff
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.ExamSession
import com.shuati.app.data.Feedback
import com.shuati.app.data.QRef
import com.shuati.app.data.Question
import com.shuati.app.data.QuizSession
import com.shuati.app.data.QuizStore
import kotlinx.coroutines.delay

// region 导航

sealed class Screen(val key: String) {
    data object Tabs : Screen("tabs")
    data class Bank(val id: String) : Screen("bank/$id")
    class Quiz(val session: QuizSession) : Screen("quiz/${System.nanoTime()}")
    data class BankList(val id: String, val wrong: Boolean) : Screen("list/$wrong/$id")
    data class Detail(val ref: QRef, val wrong: Boolean) : Screen("detail/${ref.key}")
    class Ai(val question: Question?, val ref: QRef?, val answer: List<String>?, val examId: String? = null, val logID: String? = null) : Screen("ai/${System.nanoTime()}")
    class ExamRun(val session: ExamSession) : Screen("exam/${System.nanoTime()}")
    data class ExamReportScreen(val id: String, val fresh: Boolean = false) : Screen("examReport/$id")
    data class ExamItemScreen(val examId: String, val index: Int) : Screen("examItem/$examId/$index")
    data object AiSettings : Screen("aiSettings")
    data object Format : Screen("format")
    data object Report : Screen("report")
    data object StudyLog : Screen("study-log")
    data class Prep(val id: String) : Screen("prep/$id")
    data class Memory(val bankId: String) : Screen("memory/$bankId")
    data object DailyReview : Screen("daily-review")
    data object Share : Screen("share")
}

class Navigator {
    val stack = mutableStateListOf<Screen>(Screen.Tabs)
    var tab by mutableIntStateOf(0)
    var forward = true
        private set

    val top: Screen get() = stack.last()

    fun push(s: Screen) {
        forward = true
        stack.add(s)
    }

    fun pop() {
        if (stack.size > 1) {
            forward = false
            stack.removeAt(stack.size - 1)
        }
    }

    fun popToRoot() {
        forward = false
        while (stack.size > 1) stack.removeAt(stack.size - 1)
    }

    fun replaceTop(s: Screen) {
        forward = true
        stack[stack.size - 1] = s
    }
}

val LocalNav = staticCompositionLocalOf<Navigator> { error("no navigator") }

// endregion

@Composable
fun AppRoot() {
    val nav = remember { Navigator() }
    val holder = rememberSaveableStateHolder()
    val restored = QuizStore.restoreCount
    LaunchedEffect(restored) { if (restored > 0) nav.popToRoot() }
    CompositionLocalProvider(LocalNav provides nav) {
        Box(Modifier.fillMaxSize()) {
            AuroraBackground()
            BackHandler(enabled = nav.stack.size > 1) { nav.pop() }
            AnimatedContent(
                targetState = nav.top,
                transitionSpec = {
                    val fwd = nav.forward
                    val modal: (Screen) -> Boolean = { it is Screen.Quiz || it is Screen.Ai || it is Screen.ExamRun }
                    if (modal(targetState) || modal(initialState)) {
                        if (fwd) (slideInVertically(spring(dampingRatio = 0.85f, stiffness = 380f)) { it / 3 } + fadeIn()) togetherWith
                            (fadeOut(tween(200)) + scaleOut(targetScale = 0.94f))
                        else (fadeIn(tween(250)) + scaleIn(initialScale = 0.94f)) togetherWith
                            (slideOutVertically(tween(280)) { it / 3 } + fadeOut(tween(220)))
                    } else {
                        if (fwd) (slideInHorizontally(spring(dampingRatio = 0.9f, stiffness = 420f)) { it / 2 } + fadeIn()) togetherWith
                            (slideOutHorizontally(tween(260)) { -it / 5 } + fadeOut(tween(200)))
                        else (slideInHorizontally(spring(dampingRatio = 0.9f, stiffness = 420f)) { -it / 5 } + fadeIn()) togetherWith
                            (slideOutHorizontally(tween(260)) { it / 2 } + fadeOut(tween(200)))
                    }
                },
                contentKey = { it.key },
                label = "nav"
            ) { screen ->
                holder.SaveableStateProvider(screen.key) {
                    when (screen) {
                        Screen.Tabs -> TabsScreen(nav)
                        is Screen.Bank -> BankScreen(screen.id)
                        is Screen.Quiz -> QuizScreen(screen.session)
                        is Screen.BankList -> BankQuestionListScreen(screen.id, screen.wrong)
                        is Screen.Detail -> DetailScreen(screen.ref, screen.wrong)
                        is Screen.Ai -> AiScreen(screen.question, screen.ref, screen.answer, screen.examId, screen.logID)
                        is Screen.ExamRun -> ExamRunScreen(screen.session)
                        is Screen.ExamReportScreen -> ExamReportScreenView(screen.id, screen.fresh)
                        is Screen.ExamItemScreen -> ExamItemDetailScreen(screen.examId, screen.index)
                        Screen.Report -> StudyReportScreen()
                        Screen.StudyLog -> StudyLogScreen()
                        is Screen.Prep -> ExamPrepScreen(screen.id)
                        is Screen.Memory -> MemoryCurveScreen(screen.bankId)
                        Screen.DailyReview -> DailyReviewScreen()
                        Screen.Share -> ShareScreen()
                        Screen.AiSettings -> AiSettingsScreen()
                        Screen.Format -> FormatScreen()
                    }
                }
            }
            ImportOverlay()
            RestoreDialog()
        }
    }
}

@Composable
private fun TabsScreen(nav: Navigator) {
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f)) {
            AnimatedContent(
                targetState = nav.tab,
                transitionSpec = { (fadeIn(tween(220)) + scaleIn(initialScale = 0.98f)) togetherWith fadeOut(tween(150)) },
                label = "tab"
            ) { t ->
                when (t) {
                    0 -> HomeScreen()
                    1 -> QuestionListScreen(wrong = true)
                    2 -> ExamHomeScreen()
                    3 -> QuestionListScreen(wrong = false)
                    else -> SettingsScreen()
                }
            }
        }
        TabBar(nav)
    }
}

@Composable
private fun TabBar(nav: Navigator) {
    val items = listOf(
        Triple("刷题", Icons.Rounded.MenuBook, C.Accent),
        Triple("错题本", Icons.Rounded.HighlightOff, C.Wrong),
        Triple("考试", Icons.Rounded.Timer, C.Cyan),
        Triple("收藏", Icons.Rounded.Star, C.Gold),
        Triple("设置", Icons.Rounded.Settings, C.Violet)
    )
    val wrongCount = QuizStore.wrongCount
    Row(
        Modifier
            .navigationBarsPadding()
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .fillMaxWidth()
            .glass(32.dp)
            .padding(6.dp),
        horizontalArrangement = Arrangement.SpaceAround
    ) {
        items.forEachIndexed { i, (label, icon, color) ->
            val selected = nav.tab == i
            TabItem(label, icon, color, selected, badge = if (i == 1) wrongCount else 0, modifier = Modifier.weight(1f)) {
                if (nav.tab != i) {
                    Feedback.select()
                    nav.tab = i
                }
            }
        }
    }
}

@Composable
private fun TabItem(label: String, icon: ImageVector, color: Color, selected: Boolean, badge: Int, modifier: Modifier, onClick: () -> Unit) {
    val bg = if (selected) Modifier.clip(androidx.compose.foundation.shape.RoundedCornerShape(26.dp)).background(color.copy(alpha = 0.16f)) else Modifier
    Column(
        modifier.then(bg).bounceClick(scaleTo = 0.9f) { onClick() }.padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box {
            Icon(icon, label, tint = if (selected) color else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), modifier = Modifier.size(24.dp))
            if (badge > 0) {
                Text(
                    if (badge > 99) "99+" else "$badge",
                    color = Color.White, fontSize = 9.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(start = 14.dp)
                        .clip(CircleShape)
                        .background(C.Wrong)
                        .padding(horizontal = 4.dp, vertical = 1.dp)
                )
            }
        }
        Spacer(Modifier.height(2.dp))
        Text(
            label, fontSize = 11.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
            color = if (selected) color else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
        )
    }
}

@Composable
private fun RestoreDialog() {
    val p = QuizStore.pendingRestore ?: return
    if (p.content.locked != null) {
        if (!QuizStore.isImporting) {
            androidx.compose.runtime.key(p) {
                BackupPasswordDialog(creating = false, error = p.unlockError,
                    submit = { QuizStore.unlockRestore(it) }, cancel = { QuizStore.cancelRestore() })
            }
        }
        return
    }
    val m = p.content.manifest
    val time = remember(p) { java.text.SimpleDateFormat("yyyy年M月d日 HH:mm", java.util.Locale.CHINA).format(m.createdAt) }
    androidx.compose.material3.AlertDialog(
        onDismissRequest = {},
        title = { Text("恢复这份备份？") },
        text = {
            Text(
                "来自${m.platformTitle} ${m.appVersion}，备份于 $time。\n" +
                    "包含 ${m.bankCount} 个题库（${m.questionCount} 题）、${p.content.user.records.size} 条做题记录、" +
                    "${p.content.user.wrong.size} 道错题、${m.examCount} 次考试，以及全部设置和 API Key。\n\n" +
                    "恢复后，本机现有的题库、记录和设置会被全部替换，无法撤销。"
            )
        },
        confirmButton = { androidx.compose.material3.TextButton({ QuizStore.confirmRestore() }) { Text("恢复并替换", color = C.Wrong) } },
        dismissButton = { androidx.compose.material3.TextButton({ QuizStore.cancelRestore() }) { Text("取消") } }
    )
}

@Composable
private fun ImportOverlay() {
    val notice = QuizStore.importNotice
    val last = remember { androidx.compose.runtime.mutableStateOf(notice) }
    if (notice != null) last.value = notice
    LaunchedEffect(notice?.id) {
        if (notice != null) {
            delay(3500)
            if (QuizStore.importNotice?.id == notice.id) QuizStore.importNotice = null
        }
    }
    Box(Modifier.fillMaxSize().statusBarsPadding().padding(16.dp), contentAlignment = Alignment.TopCenter) {
        AnimatedVisibility(
            visible = notice != null,
            enter = slideInVertically { -it } + fadeIn() + scaleIn(initialScale = 0.9f),
            exit = slideOutVertically { -it } + fadeOut()
        ) {
            val n = last.value ?: return@AnimatedVisibility
            Row(
                Modifier.fillMaxWidth().glass(22.dp).bounceClick { QuizStore.importNotice = null }.padding(16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    if (n.success) Icons.Rounded.CheckCircle else Icons.Rounded.Error, null,
                    tint = if (n.success) C.Correct else C.Wrong, modifier = Modifier.size(30.dp)
                )
                Spacer(Modifier.width(12.dp))
                Column {
                    Text(n.title, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    Text(n.message, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f), maxLines = 4)
                }
            }
        }
    }
    if (QuizStore.isImporting) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
            Column(Modifier.glass(28.dp).padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                CircularProgressIndicator(color = C.Accent)
                Spacer(Modifier.height(12.dp))
                Text("请稍候…", fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
