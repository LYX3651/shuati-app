package com.shuati.app

import com.shuati.app.data.*
import org.junit.Assert.*
import org.junit.Test

class ExamPrepTest {
    private val q = Question("1", QuestionType.single, "原题", answer = listOf("B"), topic = "函数", chapter = "代数", explanation = "题库解析")
    private val bank = QuestionBank("a", "数学", questions = listOf(q, q.copy(id = "2", topic = null), q.copy(id = "3", topic = null, chapter = null)))
    private val records = mapOf("a::1" to AnswerRecord(listOf("A"), false, 123L, 2, 1),
        "a::2" to AnswerRecord(listOf("B"), true, 123L, 1, 1), "b::3" to AnswerRecord(listOf("B"), true, 123L, 1, 1))

    @Test fun topicPriorityAndBankIsolation() {
        val groups = TopicGroup.map(bank, records)
        assertEquals(listOf("函数", "代数", QuestionType.single.title), groups.map { it.name })
        assertEquals(listOf("需加强", "已掌握", "未练习"), groups.map { it.state })
        val other = bank.copy(questions = listOf(q, q.copy(id = "2"), q.copy(id = "3")))
        assertEquals(50, TopicGroup.map(other, records).single().accuracy)
        val prompt = PrepNotebook().prompt(bank, records)
        assertTrue(prompt.contains("题库解析") && prompt.contains("最近错"))
        assertTrue(PrepNotebook(sources = listOf(StudySource("复习.md", "摘要"))).prompt(bank, records).contains("摘要"))
        val sample = PrepNotebook.excerpt("第一" + "x".repeat(5000) + "结尾", 300)
        assertTrue(sample.startsWith("第一") && sample.endsWith("结尾") && sample.length < 320)
    }

    @Test fun onlyFutureAlerts() {
        assertEquals(listOf(60, 30), ExamAlerts.upcoming(3600001L, 0L))
        assertEquals(listOf(30), ExamAlerts.upcoming(3600000L, 0L))
        assertTrue(ExamAlerts.upcoming(1800000L, 0L).isEmpty())
    }

    @Test fun validateGeneratedQuestions() {
        val raw = """{"items":[{"stem":"变式1","options":["一","二","三","四"],"answer":"B","why":"解释"},{"stem":"变式2","options":["一","二","三","四"],"answer":"B","why":"解释"},{"stem":"变式3","options":["一","二","三","四"],"answer":"B","why":"解释"}]}"""
        assertEquals(3, TransferSet.read(raw, "原题").size)
        assertTrue(runCatching { TransferSet.read(raw, "变式1") }.isFailure)
        assertTrue(runCatching { TransferSet.read(raw.replace("B","E"), "原题") }.isFailure)
        assertTrue(runCatching { TransferSet.read(raw.replace("四","三"), "原题") }.isFailure)
    }

    @Test fun deepSeekContracts() {
        val pages = """{"pages":[{"text":"<｜ref｜>标题<｜/ref｜><｜box｜>[[1,2]]<｜/box｜>第一段","finish_reason":"stop"},{"text":"第二段","finish_reason":"stop"}]}"""
        assertEquals("标题第一段\n第二段", PrepImport.parse(pages))
        assertTrue(runCatching { PrepImport.parse(pages.replace("stop","length")) }.isFailure)
        val result = WebSearch.parse("""{"results":[{"title":"资料","url":"https://example.org","summary":"内容","site_name":"示例","date":"2026-02-02"}]}""").single()
        assertEquals("示例", result.site)
        assertEquals("内容", result.snippet)
    }
}
