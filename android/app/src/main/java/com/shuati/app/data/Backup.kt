package com.shuati.app.data

import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.File
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

// 全局备份：题库 + 学习记录 + 考试记录 + 全部设置，三个版本（iOS / iOS Lite / 安卓）通用。
// ZIP 结构与 iOS 版 Shared/Backup.swift 保持一致，日期一律为毫秒时间戳。

@Serializable
data class BackupManifest(
    val format: String,
    val version: Int,
    val appVersion: String,
    val platform: String,
    val createdAt: Long,
    val bankCount: Int,
    val questionCount: Int,
    val examCount: Int
) {
    val platformTitle: String
        get() = when (platform) {
            "ios" -> "iOS 版"
            "ios-lite" -> "iOS 兼容版"
            "android" -> "安卓版"
            else -> platform
        }

    companion object {
        const val FORMAT = "shuati-backup"
        const val VERSION = 2
    }
}

@Serializable
data class BackupSettings(
    val soundEnabled: Boolean? = null,
    val hapticsEnabled: Boolean? = null,
    val autoRemoveThreshold: Int? = null,
    val autoNextOnCorrect: Boolean? = null,
    val animatedBackground: Boolean? = null,
    val aiBaseURL: String? = null,
    val aiModel: String? = null,
    val aiSystemPrompt: String? = null,
    val aiTemperature: Double? = null,
    val teacherEffort: String? = null,
    val reviewEffort: String? = null,
    val aiKey: String? = null,
    val webSearchEnabled: Boolean? = null,
    val searchEngine: String? = null,
    /** 各搜索服务商的 Key：bocha / zhipu / tavily */
    val searchKeys: Map<String, String>? = null,
    val aiProviders: AIProviders? = null
) {
    val hasKeys: Boolean get() = !aiKey.isNullOrEmpty() ||
        aiProviders?.items?.any { it.apiKey.isNotEmpty() } == true || searchKeys?.values?.any { it.isNotEmpty() } == true
}

/** dir：存放 bank.json 与图片的目录 */
class BackupBank(val bank: QuestionBank, val dir: File)

data class BackupContent(
    val manifest: BackupManifest,
    val settings: BackupSettings?,
    val user: UserData,
    val exams: List<ExamRecord>,
    val banks: List<BackupBank>,
    val locked: LockedSettings? = null
)

/** 已读取、等待用户确认的备份；tempDir 在恢复或取消后删除 */
class PendingRestore(val content: BackupContent, val tempDir: File, val unlockError: String? = null)

object BackupCodec {
    class BackupException(msg: String) : Exception(msg)

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    fun unlock(c: BackupContent, password: String): BackupContent {
        val locked = requireNotNull(c.locked)
        val settings = json.decodeFromString(BackupSettings.serializer(), locked.open(password).decodeToString())
        return c.copy(settings = settings, locked = null)
    }

    fun write(c: BackupContent, out: OutputStream, password: String? = null) {
        val settings = requireNotNull(c.settings)
        require(c.locked == null)
        require(!settings.hasKeys || password != null) { "备份含 API Key，请设置备份密码" }
        val manifest = c.manifest.copy(version = if (password == null) 1 else BackupManifest.VERSION)
        val header = json.encodeToString(BackupManifest.serializer(), manifest).toByteArray()
        val plain = json.encodeToString(BackupSettings.serializer(), settings).toByteArray()
        val payload = if (password != null) LockedSettings.seal(plain, password, header) else plain
        ZipOutputStream(out.buffered()).use { zip ->
            fun add(name: String, data: ByteArray) {
                zip.putNextEntry(ZipEntry(name))
                zip.write(data)
                zip.closeEntry()
            }
            add("backup.json", header)
            add(if (password == null) "settings.json" else "settings.enc", payload)
            add("userdata.json", json.encodeToString(UserData.serializer(), c.user).toByteArray())
            add("exams.json", json.encodeToString(ListSerializer(ExamRecord.serializer()), c.exams).toByteArray())
            c.banks.forEachIndexed { i, b ->
                val prefix = "banks/%04d/".format(java.util.Locale.US, i + 1)
                add(prefix + "bank.json", json.encodeToString(QuestionBank.serializer(), b.bank).toByteArray())
                assets(b.dir).forEach { f ->
                    zip.putNextEntry(ZipEntry(prefix + f.relativeTo(b.dir).invariantSeparatorsPath))
                    f.inputStream().use { it.copyTo(zip) }
                    zip.closeEntry()
                }
            }
        }
    }

    /** 题库目录下除 JSON 以外的文件（图片） */
    private fun assets(dir: File): List<File> =
        dir.walkTopDown().filter { it.isFile && !it.extension.equals("json", true) }.sortedBy { it.path }.toList()

    /** 在解压目录中查找备份根目录（允许外面多套一层文件夹） */
    fun locate(dir: File): File? =
        (listOf(dir) + (dir.listFiles()?.filter { it.isDirectory } ?: emptyList())).firstOrNull { File(it, "backup.json").isFile }

    /** 任何一部分格式不对都报错，避免恢复出残缺数据 */
    fun read(root: File): BackupContent {
        fun <T> load(s: DeserializationStrategy<T>, file: File, label: String): T = try {
            json.decodeFromString(s, file.readText())
        } catch (e: Exception) {
            throw BackupException("备份文件不完整或已损坏（$label）")
        }
        val header = File(root, "backup.json").readBytes()
        val manifest = runCatching { json.decodeFromString(BackupManifest.serializer(), header.decodeToString()) }.getOrNull()
        if (manifest == null || manifest.format != BackupManifest.FORMAT) throw BackupException("这不是刷题 App 的备份文件")
        if (manifest.version > BackupManifest.VERSION) throw BackupException("这份备份来自更新版本的 App，请先升级再导入")

        val plain = File(root, "settings.json")
        val encrypted = File(root, "settings.enc")
        val locked = when {
            manifest.version == 2 && !plain.exists() && encrypted.isFile && encrypted.length() > 44 ->
                LockedSettings(encrypted.readBytes(), header)
            manifest.version == 1 && !encrypted.exists() -> null
            else -> throw BackupException("备份文件不完整或已损坏（设置格式）")
        }
        val settings = if (locked == null) load(BackupSettings.serializer(), plain, "设置") else null
        val user = load(UserData.serializer(), File(root, "userdata.json"), "学习记录")
        val exams = load(ListSerializer(ExamRecord.serializer()), File(root, "exams.json"), "考试记录")
        val banks = mutableListOf<BackupBank>()
        val seen = mutableSetOf<String>()
        File(root, "banks").listFiles()?.filter { File(it, "bank.json").isFile }?.sortedBy { it.name }?.forEach { dir ->
            val b = load(QuestionBank.serializer(), File(dir, "bank.json"), "题库 ${dir.name}")
            // id 会用作文件夹名，必须是单层的安全名称
            if (b.id.isEmpty() || b.id == "." || b.id == ".." || b.id.contains('/') || !seen.add(b.id)) {
                throw BackupException("备份文件不完整或已损坏（题库 ${b.title}）")
            }
            banks += BackupBank(b, dir)
        }
        if (banks.size != manifest.bankCount) throw BackupException("备份文件不完整或已损坏（题库数量不符）")
        return BackupContent(manifest, settings, user.copy(studyLog = user.studyLog.takeLast(StudyLogEntry.LIMIT)), exams, banks, locked)
    }

    /** 写好新的题库目录后整体替换旧目录；中途失败会还原旧数据 */
    fun installBanks(list: List<BackupBank>, banksDir: File) {
        val fresh = File(banksDir.parentFile, "Banks.new")
        val old = File(banksDir.parentFile, "Banks.old")
        fresh.deleteRecursively()
        try {
            if (!fresh.mkdirs()) throw BackupException("无法写入存储空间")
            list.forEach { b ->
                val dest = File(fresh, b.bank.id).apply { mkdirs() }
                File(dest, "bank.json").writeText(json.encodeToString(QuestionBank.serializer(), b.bank))
                assets(b.dir).forEach { it.copyTo(File(dest, it.relativeTo(b.dir).path), overwrite = true) }
            }
            old.deleteRecursively()
            if (banksDir.exists() && !banksDir.renameTo(old)) throw BackupException("无法替换题库目录")
            if (!fresh.renameTo(banksDir)) {
                old.renameTo(banksDir)
                throw BackupException("无法替换题库目录")
            }
            old.deleteRecursively()
        } finally {
            fresh.deleteRecursively()
        }
    }

    /** 上次恢复中途被系统终止时，把旧题库目录放回原位 */
    fun recoverIfNeeded(banksDir: File) {
        val old = File(banksDir.parentFile, "Banks.old")
        if (!old.exists()) return
        if (banksDir.exists()) old.deleteRecursively() else old.renameTo(banksDir)
    }
}
