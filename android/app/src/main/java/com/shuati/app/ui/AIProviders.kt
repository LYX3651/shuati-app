package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.AIProvider
import com.shuati.app.data.AiChat
import com.shuati.app.data.Feedback
import com.shuati.app.data.Settings

private val actionInk: Color @Composable get() = if (isSystemInDarkTheme()) Color(0xFFC7BEFF) else Color(0xFF4D44C0)

@Composable
internal fun ProviderList() {
    val library = Settings.providers
    var editor by remember { mutableStateOf<AIProvider?>(null) }
    val muted = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)

    Column {
        Text("我的服务商", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = muted,
            modifier = Modifier.padding(start = 8.dp, bottom = 6.dp))
        Column(Modifier.fillMaxWidth().glass(22.dp).padding(vertical = 5.dp)) {
            library.items.forEach { provider ->
                val selected = library.activeID == provider.id
                Row(Modifier.fillMaxWidth().padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Row(
                        Modifier.weight(1f).selectable(selected, role = Role.RadioButton) {
                            if (!selected) { Feedback.select(); Settings.selectProvider(provider.id) }
                        }.padding(start = 14.dp, top = 12.dp, bottom = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        val fill = if (selected) Brush.linearGradient(listOf(C.Accent, C.Violet))
                            else Brush.linearGradient(listOf(C.Accent.copy(alpha = 0.16f), C.Violet.copy(alpha = 0.09f)))
                        Box(Modifier.size(38.dp).background(fill, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
                            Text(provider.name.take(1).uppercase(), color = if (selected) Color.White else actionInk,
                                fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(provider.name, fontWeight = FontWeight.Bold, fontSize = 17.sp,
                                maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(if (provider.configured) provider.model else "待完善配置", fontSize = 14.sp, lineHeight = 19.sp,
                                color = muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            provider.endpointURL?.host?.let { host ->
                                Text(host, fontSize = 12.sp, lineHeight = 16.sp, color = muted,
                                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        Icon(if (selected) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
                            null, Modifier.size(22.dp), tint = if (selected) actionInk else muted.copy(alpha = 0.38f))
                    }
                    IconButton(onClick = { Feedback.tap(); editor = provider }) {
                        Icon(Icons.Rounded.Edit, "编辑 " + provider.name, Modifier.size(20.dp), tint = muted)
                    }
                }
                HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = muted.copy(alpha = 0.12f))
            }
            TextButton({ Feedback.tap(); editor = AIProvider() }, Modifier.fillMaxWidth()) {
                Icon(Icons.Rounded.AddCircle, null, tint = actionInk)
                Spacer(Modifier.width(10.dp))
                Text("添加服务商", Modifier.weight(1f), fontSize = 16.sp, color = actionInk)
            }
            library.active?.takeIf { it.configured }?.let {
                HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = muted.copy(alpha = 0.12f))
                ConnectionTest(it)
            }
        }
        Text(if (library.items.isEmpty()) "可添加多个兼容 OpenAI 的接口，也可以为同一服务商保存不同的模型或密钥。"
             else "点按服务商即可切换。新请求使用勾选的接口，已缓存的讲解保持不变。",
            fontSize = 12.sp, lineHeight = 18.sp, color = muted, modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp))
    }
    editor?.let { original -> ProviderEditor(original) { editor = null } }
}

@Composable
private fun ConnectionTest(provider: AIProvider) = key(provider) {
    val scope = rememberCoroutineScope()
    var testing by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    TextButton({
        testing = true
        result = null
        AiChat.test(scope, provider) { ok, message ->
            testing = false
            result = ok to if (ok) "连接成功" else message.replace(provider.apiKey, "••••")
            if (ok) Feedback.correct() else Feedback.wrong()
        }
    }, Modifier.fillMaxWidth(), enabled = !testing && provider.configured,
        colors = ButtonDefaults.textButtonColors(contentColor = actionInk)) {
        Icon(Icons.Rounded.Bolt, null)
        Spacer(Modifier.width(10.dp))
        Text(if (testing) "测试中…" else "测试连接", Modifier.weight(1f), fontSize = 16.sp)
        if (testing) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
    }
    result?.let { (ok, message) ->
        Text(message, fontSize = 13.sp, color = if (ok) actionInk else MaterialTheme.colorScheme.error,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProviderEditor(original: AIProvider, dismiss: () -> Unit) {
    val library = Settings.providers
    val editing = library.items.any { it.id == original.id }
    // Never put a credential draft in the saved-instance bundle.
    var draft by remember(original.id) { mutableStateOf(original) }
    var showKey by remember { mutableStateOf(false) }
    var presets by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(16.dp)

    ModalBottomSheet(onDismissRequest = dismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)
            .padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (editing) "编辑服务商" else "添加服务商", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 21.sp)
                TextButton(dismiss) { Text("取消", color = actionInk) }
            }
            Box {
                GlassButton("使用服务商预设", Icons.Rounded.AutoFixHigh, Modifier.fillMaxWidth(), color = actionInk) { presets = true }
                DropdownMenu(presets, { presets = false }) {
                    Settings.presets.forEach { p ->
                        DropdownMenuItem(text = { Text(p.name) }, onClick = {
                            Feedback.select()
                            draft = draft.fill(p)
                            showKey = false
                            presets = false
                        })
                    }
                }
            }
            OutlinedTextField(draft.name, { draft = draft.copy(name = it) }, Modifier.fillMaxWidth(),
                label = { Text("显示名称") }, placeholder = { Text("例如：工作账号") }, singleLine = true, shape = shape)
            val invalid = draft.baseURL.isNotBlank() && draft.endpointURL == null
            OutlinedTextField(draft.baseURL, { draft = draft.changeAddress(it); showKey = false }, Modifier.fillMaxWidth(),
                label = { Text("API 地址") }, placeholder = { Text("https://api.example.com/v1") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri), singleLine = true, shape = shape, isError = invalid)
            if (invalid) Text("请填写有效的 HTTP 或 HTTPS 地址，不含账号、查询参数或片段。",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
            OutlinedTextField(draft.model, { draft = draft.copy(model = it) }, Modifier.fillMaxWidth(),
                label = { Text("模型名称") }, placeholder = { Text("例如：deepseek-chat") }, singleLine = true, shape = shape)
            OutlinedTextField(draft.apiKey, { draft = draft.copy(apiKey = it) }, Modifier.fillMaxWidth(),
                label = { Text("API Key") }, singleLine = true, shape = shape,
                visualTransformation = if (showKey) VisualTransformation.None else PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                trailingIcon = {
                    IconButton({ showKey = !showKey }) {
                        Icon(if (showKey) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                            if (showKey) "隐藏密钥" else "显示密钥")
                    }
                })
            Text("支持 OpenAI 兼容接口（/chat/completions）。修改 API 地址后需重新填写 Key。",
                fontSize = 12.sp, lineHeight = 18.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.72f))
            ConnectionTest(draft.trimmed())
            GlassButton(if (editing) "保存" else "保存并启用", Icons.Rounded.Check, Modifier.fillMaxWidth(),
                prominent = true, enabled = draft.name.isNotBlank() && draft.configured) {
                Settings.saveProvider(draft)
                Feedback.select()
                dismiss()
            }
            if (editing) TextButton({ confirm = true }, Modifier.fillMaxWidth()) {
                Text("删除服务商", color = MaterialTheme.colorScheme.error)
            }
        }
        if (confirm) {
            val next = library.remove(draft.id).active
            val message = when {
                library.activeID != draft.id -> "此配置及密钥将从本机移除，不影响当前服务商。"
                next == null -> "此配置及密钥将从本机移除。重新添加前将无法请求 AI 讲解。"
                else -> "此配置及密钥将从本机移除，随后切换到「${next.name}」。"
            }
            AlertDialog(onDismissRequest = { confirm = false },
                title = { Text("删除「${original.name}」？") }, text = { Text(message) },
                confirmButton = { TextButton({ Settings.removeProvider(draft.id); dismiss() }) {
                    Text("删除", color = MaterialTheme.colorScheme.error)
                } },
                dismissButton = { TextButton({ confirm = false }) { Text("取消") } })
        }
    }
}
