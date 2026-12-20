package com.shuati.app.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.FastForward
import androidx.compose.material.icons.rounded.PlaylistRemove
import androidx.compose.material.icons.rounded.SettingsBackupRestore
import androidx.compose.material.icons.rounded.Upload
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.BuildConfig
import com.shuati.app.data.AiChat
import com.shuati.app.data.Feedback
import com.shuati.app.data.LockedSettings
import com.shuati.app.data.QuizStore
import com.shuati.app.data.Settings
import com.shuati.app.data.SearchEngine
import com.shuati.app.data.WebSearch
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Search

@Composable
private fun Section(title: String, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column {
        Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), modifier = Modifier.padding(start = 8.dp, bottom = 6.dp))
        Column(Modifier.fillMaxWidth().glass(22.dp).padding(vertical = 4.dp), content = content)
        footer?.let {
            Text(it, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f), modifier = Modifier.padding(start = 8.dp, top = 6.dp, end = 8.dp))
        }
    }
}

@Composable
private fun SettingRow(icon: ImageVector, color: Color, title: String, detail: String? = null, onClick: (() -> Unit)? = null, trailing: @Composable () -> Unit = {}) {
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.bounceClick(scaleTo = 0.98f) { onClick() } else Modifier)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(32.dp).clip(RoundedCornerShape(9.dp)).background(color), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = Color.White, modifier = Modifier.size(18.dp))
        }
        Spacer(Modifier.width(12.dp))
        Text(title, modifier = Modifier.weight(1f), fontSize = 16.sp)
        detail?.let { Text(it, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), maxLines = 1) }
        trailing()
    }
}

@Composable
internal fun BackupPasswordDialog(
    creating: Boolean, error: String? = null, submit: (String) -> Unit, cancel: () -> Unit
) {
    // Keep passwords out of saved instance state.
    var password by remember { mutableStateOf("") }
    var confirmation by remember { mutableStateOf("") }
    val matches = java.text.Normalizer.normalize(password, java.text.Normalizer.Form.NFC) ==
        java.text.Normalizer.normalize(confirmation, java.text.Normalizer.Form.NFC)
    val valid = if (creating) LockedSettings.validPassword(password) && matches else password.isNotEmpty()
    AlertDialog(
        onDismissRequest = cancel,
        title = { Text(if (creating) "设置备份密码" else "解锁备份") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(if (creating) "使用至少 8 位密码保护 AI 和搜索 Key 等设置。题库和学习记录不加密。请单独保存密码，遗忘后无法恢复。"
                     else "请输入导出时设置的密码。解锁后还需确认，才会替换本机数据。")
                OutlinedTextField(password, { password = it }, label = { Text("备份密码") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    visualTransformation = PasswordVisualTransformation())
                if (creating) {
                    OutlinedTextField(confirmation, { confirmation = it }, label = { Text("再次输入密码") },
                        singleLine = true, isError = confirmation.isNotEmpty() && !matches,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        visualTransformation = PasswordVisualTransformation())
                    if (confirmation.isNotEmpty() && !matches) Text("两次输入的密码不一致", color = C.Wrong)
                }
                if (error != null) Text(error, color = C.Wrong)
            }
        },
        confirmButton = { TextButton(onClick = { submit(password) }, enabled = valid) {
            Text(if (creating) "加密并导出" else "解锁")
        } },
        dismissButton = { TextButton(onClick = cancel) { Text("取消") } }
    )
}

@Composable
fun SettingsScreen() {
    val nav = LocalNav.current
    val doImport = rememberImporter()
    var showPassword by remember { mutableStateOf(false) }
    var exportPassword by remember { mutableStateOf<String?>(null) }
    val doExport = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")) { uri ->
        val password = exportPassword
        exportPassword = null
        uri?.let { QuizStore.exportBackup(it, password) }
    }
    if (showPassword) {
        BackupPasswordDialog(creating = true, submit = {
            showPassword = false
            exportPassword = it
            doExport.launch(QuizStore.backupFileName())
        }, cancel = { showPassword = false })
    }
    var thresholdMenu by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf<Pair<String, () -> Unit>?>(null) }
    var deleteBank by remember { mutableStateOf<String?>(null) }
    val thresholds = listOf(0 to "不自动移出", 1 to "答对 1 次", 2 to "连续答对 2 次", 3 to "连续答对 3 次", 5 to "连续答对 5 次")

    Column(Modifier.fillMaxSize()) {
        ScreenHeader("设置")
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Section("AI") {
                SettingRow(Icons.Rounded.AutoAwesome, C.Violet, "AI 讲解接口", if (Settings.aiConfigured) Settings.aiModel else "未配置", onClick = { Feedback.tap(); nav.push(Screen.AiSettings) }) {
                    Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.4f))
                }
            }
            Section("学习记录") {
                SettingRow(Icons.Rounded.History, C.Violet, "使用日志", onClick = { nav.push(Screen.StudyLog) })
            }
            Section("练习") {
                SettingRow(Icons.Rounded.VolumeUp, C.Pink, "答题音效") {
                    Switch(Settings.soundEnabled, { Settings.soundEnabled = it; Feedback.select() }, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
                }
                SettingRow(Icons.Rounded.Vibration, C.Cyan, "触感反馈") {
                    Switch(Settings.hapticsEnabled, { Settings.hapticsEnabled = it; Feedback.select() }, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
                }
                SettingRow(Icons.Rounded.FastForward, C.Correct, "答对自动下一题") {
                    Switch(Settings.autoNextOnCorrect, { Settings.autoNextOnCorrect = it }, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
                }
                SettingRow(Icons.Rounded.AutoFixHigh, C.Violet, "动态背景") {
                    Switch(Settings.animatedBackground, { Settings.animatedBackground = it; Feedback.select() }, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
                }
                Box {
                    SettingRow(
                        Icons.Rounded.PlaylistRemove, C.Wrong, "错题自动移出",
                        thresholds.firstOrNull { it.first == Settings.autoRemoveThreshold }?.second ?: "",
                        onClick = { thresholdMenu = true }
                    )
                    DropdownMenu(thresholdMenu, { thresholdMenu = false }, Modifier.align(Alignment.CenterEnd)) {
                        thresholds.forEach { (v, label) ->
                            DropdownMenuItem(text = { Text(label) }, onClick = { Settings.autoRemoveThreshold = v; thresholdMenu = false })
                        }
                    }
                }
            }
            Section("题库管理", "长按或点右侧删除按钮可删除题库。也可以在文件管理器 / 微信中用本应用打开题库文件，一键导入。") {
                QuizStore.banks.forEach { b ->
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(b.title, maxLines = 1)
                            Text("${b.questions.size} 题", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f))
                        }
                        IconButton({ deleteBank = b.id }) { Icon(Icons.Rounded.Delete, null, tint = C.Wrong.copy(alpha = 0.8f)) }
                    }
                }
                SettingRow(Icons.Rounded.Download, C.Accent, "导入题库（.zip / .json）", onClick = { Feedback.tap(); doImport() })
                SettingRow(Icons.Rounded.Description, Color(0xFF8E8E9A), "题库格式说明", onClick = { Feedback.tap(); nav.push(Screen.Format) })
            }
            Section("全局备份", "包含全部题库、做题记录、错题、收藏、考试记录、AI 讲解和所有设置。iOS 版、iOS 兼容版、安卓版的备份可以互相导入。\n配置了 AI 或搜索 Key 时，导出需设置密码。仅设置加密，题库和记录仍可读取。") {
                SettingRow(Icons.Rounded.Upload, C.Correct, "导出全局备份", onClick = { Feedback.tap(); if (Settings.backup().hasKeys) showPassword = true else doExport.launch(QuizStore.backupFileName()) })
                SettingRow(Icons.Rounded.SettingsBackupRestore, C.Violet, "从备份恢复", onClick = { Feedback.tap(); doImport() })
            }
            Section("数据") {
                listOf<Pair<String, () -> Unit>>(
                    "清空全部错题" to { QuizStore.clearWrong() },
                    "清空全部收藏" to { QuizStore.clearFavorites() },
                    "清空全部做题记录" to { QuizStore.resetAllRecords() },
                    "清空 AI 讲解缓存" to { QuizStore.clearAI() }
                ).forEach { item ->
                    Text(
                        item.first, color = C.Wrong, fontSize = 16.sp,
                        modifier = Modifier.fillMaxWidth().bounceClick(scaleTo = 0.98f) { confirm = item }.padding(horizontal = 16.dp, vertical = 13.dp)
                    )
                }
            }
            Section("关于") {
                SettingRow(Icons.Rounded.Bolt, C.Gold, "版本", BuildConfig.VERSION_NAME)
                SettingRow(Icons.Rounded.Description, C.Cyan, "题目总数", "${QuizStore.totalQuestions}")
            }
        }
    }

    confirm?.let { (title, action) ->
        AlertDialog(
            onDismissRequest = { confirm = null },
            title = { Text("$title？") },
            text = { Text("此操作不可撤销") },
            confirmButton = { TextButton({ action(); Feedback.tap(); confirm = null }) { Text("确认清空", color = C.Wrong) } },
            dismissButton = { TextButton({ confirm = null }) { Text("取消") } }
        )
    }
    deleteBank?.let { id ->
        AlertDialog(
            onDismissRequest = { deleteBank = null },
            title = { Text("删除「${QuizStore.bank(id)?.title ?: ""}」？") },
            text = { Text("相关错题、收藏也会被清除") },
            confirmButton = { TextButton({ QuizStore.deleteBank(id); deleteBank = null }) { Text("删除", color = C.Wrong) } },
            dismissButton = { TextButton({ deleteBank = null }) { Text("取消") } }
        )
    }
}

@Composable
fun AiSettingsScreen() {
    val scope = rememberCoroutineScope()
    var presetMenu by remember { mutableStateOf(false) }
    var showKey by remember { mutableStateOf(false) }
    var testing by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var engineMenu by remember { mutableStateOf(false) }
    val fieldColors = OutlinedTextFieldDefaults.colors(
        focusedBorderColor = C.Accent, unfocusedBorderColor = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.15f),
        focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent
    )

    Column(Modifier.fillMaxSize().imePadding()) {
        ScreenHeader("AI 讲解接口", back = true)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Section("服务商", "支持所有 OpenAI 兼容接口（/chat/completions）。选择预设后再填写自己的 API Key 即可。") {
                Box {
                    SettingRow(Icons.Rounded.AutoFixHigh, C.Violet, "快速选择服务商", onClick = { presetMenu = true }) {
                        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.4f))
                    }
                    DropdownMenu(presetMenu, { presetMenu = false }, Modifier.align(Alignment.CenterEnd)) {
                        Settings.presets.forEach { p ->
                            DropdownMenuItem(text = { Text(p.name) }, onClick = { Settings.apply(p); presetMenu = false; Feedback.select() })
                        }
                    }
                }
            }
            Section("接口配置", "API Key 只保存在本机，只会发送到你填写的 API 地址。") {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedTextField(
                        Settings.aiBaseURL, { Settings.aiBaseURL = it }, Modifier.fillMaxWidth(),
                        label = { Text("API 地址") }, placeholder = { Text("https://api.example.com/v1") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri), colors = fieldColors, shape = RoundedCornerShape(16.dp)
                    )
                    OutlinedTextField(
                        Settings.aiKey, { Settings.aiKey = it }, Modifier.fillMaxWidth(),
                        label = { Text("API Key") }, placeholder = { Text("sk-...") }, singleLine = true,
                        visualTransformation = if (showKey) VisualTransformation.None else PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        trailingIcon = {
                            IconButton({ showKey = !showKey }) { Icon(if (showKey) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility, null) }
                        },
                        colors = fieldColors, shape = RoundedCornerShape(16.dp)
                    )
                    OutlinedTextField(
                        Settings.aiModel, { Settings.aiModel = it }, Modifier.fillMaxWidth(),
                        label = { Text("模型名称") }, placeholder = { Text("例如 deepseek-chat") }, singleLine = true,
                        colors = fieldColors, shape = RoundedCornerShape(16.dp)
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("温度（创造性）", fontSize = 13.sp, modifier = Modifier.weight(1f), color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                        Text(String.format("%.1f", Settings.aiTemperature), fontSize = 13.sp)
                    }
                    Slider(
                        Settings.aiTemperature, { Settings.aiTemperature = (it * 10).toInt() / 10f }, valueRange = 0f..1.5f,
                        colors = SliderDefaults.colors(thumbColor = C.Violet, activeTrackColor = C.Violet)
                    )
                }
            }
            Section("连接测试") {
                SettingRow(Icons.Rounded.Bolt, C.Gold, if (testing) "测试中…" else "测试连接", onClick = if (testing || !Settings.aiConfigured) null else ({
                    testing = true
                    result = null
                    AiChat.test(scope) { ok, msg ->
                        testing = false
                        result = ok to msg
                        if (ok) Feedback.correct() else Feedback.wrong()
                    }
                })) {
                    if (testing) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = C.Accent)
                }
                result?.let { (ok, msg) ->
                    Text(
                        (if (ok) "✅ " else "❌ ") + msg, fontSize = 13.sp,
                        color = if (ok) C.Correct else C.Wrong,
                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                    )
                }
            }
            Section(
                "联网搜索",
                "遇到较新的时事、政策类题目时，AI 会自行决定是否联网搜索并阅读网页，回答末尾附参考来源。需要模型支持工具调用（DeepSeek、通义千问、Kimi、智谱、GPT 等均支持）。博查、Tavily 注册即送免费额度；AI 接口用智谱时，选「智谱 Web Search」可直接复用 AI 的 Key。"
            ) {
                SettingRow(Icons.Rounded.Language, C.Cyan, "允许 AI 联网搜索") {
                    Switch(Settings.webSearchEnabled, { Settings.webSearchEnabled = it; Feedback.select() }, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
                }
                if (Settings.webSearchEnabled) {
                    Box {
                        SettingRow(Icons.Rounded.Search, C.Accent, "搜索服务", Settings.searchEngine.title, onClick = { engineMenu = true })
                        DropdownMenu(engineMenu, { engineMenu = false }, Modifier.align(Alignment.CenterEnd)) {
                            SearchEngine.entries.forEach { e ->
                                DropdownMenuItem(text = { Text(e.title) }, onClick = { Settings.searchEngine = e; engineMenu = false; Feedback.select() })
                            }
                        }
                    }
                    Column(Modifier.padding(horizontal = 14.dp, vertical = 6.dp)) {
                        OutlinedTextField(
                            Settings.searchKey, { Settings.searchKey = it }, Modifier.fillMaxWidth(),
                            label = { Text("搜索 API Key") }, placeholder = { Text(Settings.searchEngine.keyHint, fontSize = 13.sp) }, singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                            colors = fieldColors, shape = RoundedCornerShape(16.dp)
                        )
                        val ok = WebSearch.effectiveKey().isNotEmpty()
                        Text(
                            if (ok) "✅ 已启用：AI 会在需要时自动搜索" else "⚠️ 填写搜索 Key 后，AI 才能联网",
                            fontSize = 12.sp, color = if (ok) C.Correct else C.Gold,
                            modifier = Modifier.padding(top = 6.dp, start = 4.dp)
                        )
                    }
                }
            }
            Section("系统提示词", "可以自定义 AI 老师的讲解风格，例如“请结合法条讲解”或“用通俗的比喻讲解”。") {
                Column(Modifier.padding(14.dp)) {
                    OutlinedTextField(
                        Settings.aiPrompt, { Settings.aiPrompt = it }, Modifier.fillMaxWidth().heightIn(min = 120.dp),
                        colors = fieldColors, shape = RoundedCornerShape(16.dp)
                    )
                    TextButton({ Settings.aiPrompt = Settings.DEFAULT_PROMPT }) { Text("恢复默认提示词", color = C.Accent) }
                }
            }
        }
    }
}
