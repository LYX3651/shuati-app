package com.shuati.app.data

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.Charset
import java.util.concurrent.TimeUnit

class PrepImport(val name: String, private val ext: String, private val data: ByteArray) {
    val local get() = ext in setOf("md","txt","markdown")

    private fun plain(): String {
        val bom = data.take(2).map { it.toInt() and 255 }
        val cs = if (bom == listOf(255,254) || bom == listOf(254,255)) Charsets.UTF_16 else Charsets.UTF_8
        val text = runCatching { cs.newDecoder().decode(ByteBuffer.wrap(data)).toString() }
            .getOrElse { Charset.forName("GB18030").newDecoder().decode(ByteBuffer.wrap(data)).toString() }
        require('\u0000' !in text) { "请将文本另存为 UTF-8" }
        return text.removePrefix("\uFEFF")
    }

    suspend fun source(key: String): StudySource = withContext(Dispatchers.IO) {
        val text = if (local) plain() else {
            require(key.isNotEmpty()) { "请在设置中配置 DeepSeek 官方服务或搜索 Key" }
            val form = MultipartBody.Builder().setType(MultipartBody.FORM)
                .addFormDataPart("purpose", "text_recognition")
                .addFormDataPart("file", "material.$ext", data.toRequestBody("application/octet-stream".toMediaType())).build()
            val request = Request.Builder().url("https://api.deepseek.com/v1/tools/ocr")
                .header("Authorization", "Bearer $key").post(form).build()
            client.newCall(request).execute().use {
                if (!it.isSuccessful) throw AiHttpException(it.code, "DeepSeek 识别失败，请检查 Key、余额或文件格式")
                parse(it.body?.string().orEmpty())
            }
        }
        val clean = text.trim()
        require(clean.isNotEmpty()) { "没有可用文字，请检查文件" }
        require(clean.length <= 120000) { "超过 12 万字，请拆分资料" }
        StudySource(name, clean)
    }

    companion object {
        private val client by lazy {
            OkHttpClient.Builder().followRedirects(false).retryOnConnectionFailure(false)
                .readTimeout(195, TimeUnit.SECONDS).writeTimeout(120, TimeUnit.SECONDS)
                .callTimeout(200, TimeUnit.SECONDS).build()
        }

        fun parse(raw: String): String {
            val pages = JSONObject(raw).getJSONArray("pages")
            require(pages.length() > 0) { "未识别到内容" }
            return (0 until pages.length()).joinToString("\n") {
                val page = pages.getJSONObject(it)
                require(page.optString("finish_reason") == "stop") { "识别不完整，请拆分文件" }
                page.getString("text")
            }.replace(Regex("(?s)<｜box｜>.*?<｜/box｜>|<｜/?ref｜>"), "")
        }

        suspend fun read(context: Context, uri: Uri): PrepImport = withContext(Dispatchers.IO) {
            val resolver = context.contentResolver
            val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            } ?: "备考资料"
            val ext = name.substringAfterLast('.', "").lowercase().ifBlank {
                MimeTypeMap.getSingleton().getExtensionFromMimeType(resolver.getType(uri)).orEmpty()
            }
            require(ext in setOf("txt","md","markdown","doc","docx","ppt","pptx","pdf","png","jpg","jpeg","bmp","gif","webp","tif","tiff")) {
                "不支持该格式，照片请导出为 JPG 或 PNG"
            }
            val out = ByteArrayOutputStream()
            resolver.openInputStream(uri)?.use { stream ->
                val buffer = ByteArray(65536)
                while (true) {
                    val n = stream.read(buffer)
                    if (n < 0) break
                    require(out.size() + n <= 20 * 1024 * 1024) { "文件超过 20 MB，请拆分后添加" }
                    out.write(buffer, 0, n)
                }
            }
            require(out.size() > 0) { "无法读取文件或文件为空" }
            PrepImport(name, ext, out.toByteArray())
        }
    }
}
