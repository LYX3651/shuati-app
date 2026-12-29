package com.shuati.app

import com.shuati.app.data.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.util.zip.ZipFile

/** 题型解析与跨平台备份。IOS_BACKUP 指向 iOS 恢复后重新导出的 ZIP 时，逐项核对内容没有变化 */
class BackupTest {
    private val fixturePassword = "ShuatiTest034"
    private val png = ByteArray(300) { (it * 7).toByte() }

    private val banks = listOf(
        QuestionBank("law-2026", "民法题库", "含五种题型", 1_765_000_000_123, listOf(
            Question("1", QuestionType.single, "单选题干 \"引号\"\n第二行", listOf(QOption("A", "甲"), QOption("B", "乙"), QOption("C", "丙"), QOption("D", "丁")), listOf("B"), "解析", "第一章", "images/图1.png"),
            Question("2", QuestionType.multiple, "多选题干", listOf(QOption("A", "甲"), QOption("B", "乙"), QOption("C", "丙")), listOf("A", "C"), null, "第一章"),
            Question("3", QuestionType.judge, "判断题干", listOf(QOption("A", "正确"), QOption("B", "错误")), listOf("A")),
            Question("4", QuestionType.fill, "第一空____，第二空____。", emptyList(), listOf("乙", "甲"), null, "第二章"),
            Question("5", QuestionType.essay, "简述民事法律行为有效的条件。", emptyList(), listOf("1. 行为人具有相应的民事行为能力；\n2. 意思表示真实；\n3. 不违反强制性规定。"), "按三点记忆", "第二章")
        )),
        QuestionBank("edu", "教育学基础", null, 1_764_000_000_456, (1..20).map {
            Question("$it", QuestionType.single, "教育学第 $it 题", listOf(QOption("A", "选项一"), QOption("B", "选项二"), QOption("C", "选项三"), QOption("D", "选项四")), listOf("A"), null, "第${(it - 1) / 5 + 1}章")
        })
    )
    private val user = UserData(
        // Multiple days, graded and ungraded actions, live and cached AI events for the history screenshots.
        studyLog = listOf(
            StudyLogEntry("test-event", "law-2026::1", "民法题库", "下列哪一项属于民事法律行为？", "顺序练习",
                1_765_100_000_789, 12_300, "A. 拾得遗失物", "B. 签订买卖合同", "wrong", 3, 1,
                listOf(StudyAI(1_765_100_024_789, "ask"), StudyAI(1_765_100_040_789, "follow"))),
            StudyLogEntry("review", "edu::1", "教育学基础", "根据学习者已有的知识与能力，采用不同的教学方法，体现了哪一教学原则？", "错题练习",
                1_765_099_874_000, 28_900, "C. 因材施教", "C. 因材施教", "right", 1, 1),
            StudyLogEntry("practice", "edu::3", "教育学基础", "提出最近发展区理论的心理学家是？", "随机练习",
                1_765_099_784_000, 9_700, "B. 维果茨基", "B. 维果茨基", "right", 4, 3,
                listOf(StudyAI(1_765_099_794_000, "cache"))),
            StudyLogEntry("explain", "law-2026::5", "民法题库", "简述民事法律行为有效的条件。", "题库浏览",
                1_765_013_600_000, 0, "", "", "ai", 0, 0, listOf(StudyAI(1_765_013_600_000, "ask"))),
            StudyLogEntry("exam", "edu::2", "教育学基础", "学习迁移主要有哪几种形式？", "模拟考试",
                1_765_013_324_000, 74_000, "A. 正迁移 · C. 负迁移", "A. 正迁移 · C. 负迁移", "right", 2, 1)
        ),
        records = mapOf("law-2026::1" to AnswerRecord(listOf("A"), false, 1_765_100_000_789, 3, 1,
            MemorySlot(0, 1_765_100_600_789)), "edu::1" to AnswerRecord(listOf("A"), true, 1_765_100_000_001, 1, 1)),
        wrong = mapOf("law-2026::1" to WrongEntry(2, 1, 1_765_100_000_789, listOf("A")), "law-2026::4" to WrongEntry(1, 0, 1_765_100_000_555), "edu::2" to WrongEntry(1, 0, 1_765_100_000_333, listOf("C"))),
        favorites = mapOf("law-2026::5" to 1_765_100_000_111, "edu::3" to 1_765_100_000_222),
        aiCache = mapOf("law-2026::1" to "### 考点\n\$x^2\$ 😀"),
        sequence = mapOf("law-2026" to 3),
        daily = mapOf("2026-12-14" to 12), dailyCorrect = mapOf("2026-12-14" to 9)
    )
    private val exams = listOf(ExamRecord("e1", 1_765_200_000_999, "民法题库 · 模拟考试", "law-2026", 480, 123.5, false,
        listOf(ExamItem("law-2026::1", "第一章", QuestionType.single, listOf("B"), true, 12.25, listOf("C", "B", "A", "D"))), "分析"))
    private val settings = BackupSettings(false, true, 3, true, false, "https://example.com/v1", "qwen-plus", "提示词", 0.3,
        "test-key", true, "tavily", mapOf("bocha" to "k1", "zhipu" to "", "tavily" to "k3", "deepseek" to "test-search-deepseek"),
        AIProviders(listOf(
            AIProvider("quick", "日常练习", "https://fast.example.org/v1", "deepseek-chat", "test-key-fast"),
            AIProvider("study", "考试精讲", "https://example.com/v1", "qwen-plus", "test-key"),
            AIProvider("local", "自建服务", "https://local.example.org/v1", "study-assistant", "test-key-local")
        ), "study"), teacherEffort = "low", reviewEffort = "high")

    private fun unzip(zip: File, dest: File) {
        dest.deleteRecursively()
        ZipFile(zip).use { z ->
            z.entries().asSequence().filter { !it.isDirectory }.forEach { e ->
                val f = File(dest, e.name)
                f.parentFile!!.mkdirs()
                z.getInputStream(e).use { i -> f.outputStream().use { i.copyTo(it) } }
            }
        }
    }

    private fun check(c: BackupContent) {
        assertEquals(user, c.user)
        assertEquals(exams, c.exams)
        assertEquals(settings, c.settings)
        assertEquals(banks.associateBy { it.id }, c.banks.associate { it.bank.id to it.bank })
        val law = c.banks.first { it.bank.id == "law-2026" }
        assertArrayEquals(png, File(law.dir, "images/图1.png").readBytes())
    }

    @Test
    fun providerMigrationSwitchAndDeletion() {
        val empty = AIProviders.legacy(null, null, null)
        assertTrue(empty.items.isEmpty())
        val old = AIProviders.legacy("https://example.org/v1", "legacy", "old-secret")
        val first = old.active!!
        val second = first.copy(id = "second", model = "other", apiKey = "another-key")
        val saved = old.save(second)
        assertEquals(second, saved.active)
        assertEquals(first, saved.select(first.id).active)
        assertEquals(second, saved.save(first.copy(name = "renamed")).active)
        assertEquals(first, saved.remove(second.id).active)
        assertNull(saved.remove(second.id).remove(first.id).active)
        assertEquals("", first.changeAddress("https://other.example/v1").apiKey)
        assertFalse(first.copy(baseURL = "file:///tmp/test").configured)
        assertTrue(first.copy(baseURL = "localhost:8080/v1").configured)
        assertTrue(BackupSettings(aiProviders = saved.save(first.copy(apiKey = "")).select(first.id)).hasKeys)
        assertEquals(2, AIProviders(listOf(first, first), "missing").normalized().items.map { it.id }.distinct().size)
    }

    @Test
    fun writeAndReadBack() {
        val assets = File("build/backup-test/assets").apply { deleteRecursively() }
        File(assets, "law-2026/images").mkdirs()
        File(assets, "law-2026/images/图1.png").writeBytes(png)
        File(assets, "edu").mkdirs()
        val manifest = BackupManifest(BackupManifest.FORMAT, BackupManifest.VERSION, "0.3.0", "android", 1_765_300_000_000, 2, 25, 1)
        val zip = File("build/backup-android.zip")
        val source = BackupContent(manifest, settings, user, exams, banks.map { b -> BackupBank(b, File(assets, b.id)) })
        assertThrows(IllegalArgumentException::class.java) {
            BackupCodec.write(source, java.io.ByteArrayOutputStream())
        }
        zip.outputStream().use { BackupCodec.write(source, it, fixturePassword) }
        val dir = File("build/backup-test/read")
        unzip(zip, dir)
        assertFalse(File(dir, "settings.json").exists())
        assertTrue(File(dir, "settings.enc").isFile)
        assertFalse(dir.walkTopDown().filter { it.isFile }.any { it.readText().contains("test-key") })
        val locked = BackupCodec.read(BackupCodec.locate(dir)!!)
        assertEquals(2, locked.manifest.version)
        assertNull(locked.settings)
        assertThrows(java.security.GeneralSecurityException::class.java) { BackupCodec.unlock(locked, "wrong-password") }
        val c = BackupCodec.unlock(locked, fixturePassword)
        check(c)

        // 安装到题库目录后，旧题库被替换，图片保留
        val target = File("build/backup-test/Banks").apply { deleteRecursively(); mkdirs() }
        File(target, "old").mkdirs()
        BackupCodec.installBanks(c.banks, target)
        assertEquals(setOf("law-2026", "edu"), target.list()!!.toSet())
        assertArrayEquals(png, File(target, "law-2026/images/图1.png").readBytes())

        // 残缺的备份要拒绝
        File(dir, "userdata.json").writeText("{\"records\": 1}")
        assertThrows(BackupCodec.BackupException::class.java) { BackupCodec.read(dir) }
    }

    @Test
    fun readIosBackup() {
        val path = System.getenv("IOS_BACKUP")
        org.junit.Assume.assumeTrue(!path.isNullOrBlank())
        val inputs = listOfNotNull(path, System.getenv("IOS_LITE_BACKUP"))
        inputs.forEachIndexed { index, input ->
            val dir = File("build/backup-test/ios-$index")
            unzip(File(input), dir)
            val locked = BackupCodec.read(BackupCodec.locate(dir)!!)
            assertEquals(2, locked.manifest.version)
            val c = BackupCodec.unlock(locked, fixturePassword)
            assertEquals(if (index == 0) "ios" else "ios-lite", c.manifest.platform)
            check(c)
        }
        println("IOS_BACKUP_OK")
    }

    @Test
    fun protectsSearchKeysAndRejectsChanges() {
        val config = BackupSettings(searchKeys = mapOf("bocha" to "test-search"))
        assertTrue(config.hasKeys)
        val header = "backup".toByteArray()
        val plain = "测试数据".toByteArray()
        val password = "备份测试🔐1234"
        val bytes = LockedSettings.seal(plain, password, header)
        assertFalse(bytes.contentEquals(LockedSettings.seal(plain, password, header)))
        assertArrayEquals(plain, LockedSettings(bytes, header).open(password))
        assertThrows(java.security.GeneralSecurityException::class.java) {
            LockedSettings(bytes, "modified".toByteArray()).open(password)
        }
        bytes[32] = (bytes[32].toInt() xor 1).toByte()
        assertThrows(java.security.GeneralSecurityException::class.java) { LockedSettings(bytes, header).open(password) }
    }

    @Test
    fun keylessExportAndLegacyImport() {
        val manifest = BackupManifest(BackupManifest.FORMAT, 1, "0.3.3", "android", 1L, 0, 0, 0)
        val empty = BackupSettings(aiKey = "", searchKeys = mapOf("bocha" to ""))
        val source = BackupContent(manifest, empty, user, emptyList(), emptyList())
        val zip = File("build/legacy.zip")
        zip.outputStream().use { BackupCodec.write(source, it) }
        val dir = File("build/backup-test/legacy")
        unzip(zip, dir)
        assertEquals(empty, BackupCodec.read(dir).settings)
        File(dir, "settings.json").writeText("""{"aiKey":"legacy-test"}""")
        assertEquals("legacy-test", BackupCodec.read(dir).settings?.aiKey)
        File(dir, "settings.enc").writeBytes(ByteArray(50))
        assertThrows(BackupCodec.BackupException::class.java) { BackupCodec.read(dir) }
    }

    @Test
    fun activeTimeAndAttemptIdentity() {
        var ms = 0L
        val timer = StudyClock { ms }
        timer.show(2, true)
        val id = timer.logID(2)
        ms += 500
        timer.show(2, false)
        ms += 9_000
        timer.show(0, true)
        ms += 700
        timer.show(2, true)
        ms += 300
        assertEquals(800L, timer.finish(2))
        ms += 100
        assertEquals(800L, timer.finish(2))
        assertEquals(700L, timer.elapsed(0))
        timer.reset()
        assertNotEquals(id, timer.logID(2))
        assertEquals(0L, timer.elapsed(2))
    }

    @Test
    fun answerHistoryUsesDisplayedOptionsAndDistinguishesCache() {
        val q = banks.first().questions.first()
        val action = StudyAction("test", QRef("law-2026", "1"), q, "模拟考试",
            selected = listOf("D"), displayed = listOf("A"), correct = false, durationMs = 1430)
        val row = action.entry("民法题库", user.records["law-2026::1"], listOf(StudyAI(100, "cache")))
        assertEquals(2, row.attempts - row.correctCount)
        assertEquals("wrong", row.result)
        assertEquals("A. 甲", row.choice)
        assertEquals("B. 乙", row.expected)
        assertFalse(row.asked)
        assertTrue(row.copy(ai = row.ai + StudyAI(200, "follow")).asked)
    }

    @Test
    fun calculationRequiresExplicitBankBoolean() {
        val questions = """[{"stem":"1+2=____","answer":"3","requiresCalculation":true}]"""
        fun parse(value: String) = BankParser.parse(
            """{"title":"数学","questions":$questions,"requiresCalculation":$value}""", "t")
        assertFalse(BankParser.parse(questions, "数学").requiresCalculation)
        assertFalse(BankParser.parse("""{"questions":$questions}""", "数学").requiresCalculation)
        for (value in listOf("false", "null", "1", "\"true\"")) assertFalse(parse(value).requiresCalculation)
        val bank = parse("true")
        assertTrue(bank.requiresCalculation)
        val json = kotlinx.serialization.json.Json
        val text = json.encodeToString(QuestionBank.serializer(), bank)
        assertTrue(json.decodeFromString(QuestionBank.serializer(), text).requiresCalculation)
        assertTrue(BankParser.parse(text, "t").requiresCalculation)
    }

    @Test
    fun parseTypes() {
        fun q(json: String) = BankParser.parse("""{"title":"t","questions":[$json]}""", "t").questions.single()
        q("""{"type":"fill","stem":"甲____乙____","answer":["乙","甲"]}""").let {
            assertEquals(QuestionType.fill, it.type)
            assertEquals(listOf("乙", "甲"), it.answer)
            assertEquals("(1) 乙\n(2) 甲", it.answerDisplay)
        }
        assertEquals(QuestionType.essay, q("""{"type":"简答题","stem":"简述","参考答案":"要点"}""").type)
        assertEquals(listOf("要点"), q("""{"type":"简答题","stem":"简述","参考答案":"要点"}""").answer)
        assertEquals(QuestionType.fill, q("""{"stem":"首都是____","answer":"北京"}""").type)
        assertEquals(QuestionType.essay, q("""{"stem":"简述光合作用","answer":"……"}""").type)
        assertEquals(QuestionType.judge, q("""{"stem":"地球是圆的","answer":"对"}""").type)
        assertEquals(QuestionType.judge, q("""{"stem":"地球是圆的","answer":true}""").type)
        assertEquals(QuestionType.multiple, q("""{"stem":"选","options":["A. 1","B. 2","C. 3"],"answer":"AC"}""").type)
        // 保存后重新读取，答案顺序和题型不变
        val bank = QuestionBank("b", "b", null, 1, listOf(Question("1", QuestionType.fill, "____ ____", emptyList(), listOf("z", "a"))))
        val text = kotlinx.serialization.json.Json { encodeDefaults = true }.encodeToString(QuestionBank.serializer(), bank)
        assertEquals(bank.questions, BankParser.parse(text, "b").questions)
        assertEquals(12, BankParser.parse(SampleBank.JSON, "s").questions.size)
    }
}
