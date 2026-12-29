package com.shuati.app.data

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

/** 宽松的题库 JSON 解析器，规则与 iOS 版一致 */
object BankParser {

    class ParseException(msg: String) : Exception(msg)

    private val positives = setOf("正确", "对", "√", "是", "true", "True", "T", "✓")

    fun parse(text: String, fallbackTitle: String): QuestionBank {
        val root = try {
            JSONTokener(text.trimStart('﻿')).nextValue()
        } catch (e: Exception) {
            throw ParseException("题库文件不是有效的 JSON")
        }
        var title = fallbackTitle
        var subtitle: String? = null
        var id: String? = null
        var importedAt = 0L
        var requiresCalculation = false
        var raw: JSONArray? = null

        when (root) {
            is JSONObject -> {
                title = str(root, "title", "name", "标题", "题库名称") ?: fallbackTitle
                subtitle = str(root, "subtitle", "description", "desc", "说明")
                id = str(root, "id", "bankId", "bank_id")
                importedAt = root.optLong("importedAt", 0L)
                requiresCalculation = root.opt("requiresCalculation") as? Boolean ?: false
                for (k in listOf("questions", "items", "data", "list", "题目")) {
                    val a = root.optJSONArray(k)
                    if (a != null) { raw = a; break }
                }
            }
            is JSONArray -> raw = root
            else -> throw ParseException("题库文件不是有效的 JSON")
        }

        val list = mutableListOf<Question>()
        val used = mutableSetOf<String>()
        val arr = raw ?: JSONArray()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            var q = parseQuestion(o, i) ?: continue
            if (q.id in used) q = q.copy(id = "${q.id}_${i + 1}")
            used += q.id
            list += q
        }
        if (list.isEmpty()) throw ParseException("题库中没有可识别的题目")
        val bankId = sanitize(id ?: title).ifBlank { "bank-" + System.currentTimeMillis() }
        return QuestionBank(bankId, title, subtitle, importedAt, list, requiresCalculation)
    }

    fun sanitize(s: String): String =
        s.replace(Regex("[/\\\\:*?\"<>|\\n\\r\\t]"), "_").trim()

    private fun parseQuestion(d: JSONObject, index: Int): Question? {
        val stem = str(d, "stem", "question", "title", "content", "题干", "题目") ?: return null
        val id = str(d, "id", "qid", "no", "number", "序号") ?: "q${index + 1}"
        var options = parseOptions(d.opt("options") ?: d.opt("choices") ?: d.opt("选项"))
        val rawAnswer = d.opt("answer") ?: d.opt("answers") ?: d.opt("correct") ?: d.opt("答案") ?: d.opt("参考答案")
        val typeStr = (str(d, "type", "kind", "题型") ?: "").lowercase()

        var type = when {
            listOf("multiple", "multi", "多选", "checkbox").any { typeStr.contains(it) } -> QuestionType.multiple
            listOf("judge", "判断", "truefalse", "true_false", "tf", "bool").any { typeStr.contains(it) } -> QuestionType.judge
            listOf("single", "单选", "radio").any { typeStr.contains(it) } -> QuestionType.single
            listOf("fill", "blank", "填空", "completion").any { typeStr.contains(it) } -> QuestionType.fill
            listOf("essay", "short", "简答", "问答", "论述", "名词解释", "主观", "计算", "案例", "subjective").any { typeStr.contains(it) } -> QuestionType.essay
            options.isEmpty() && rawAnswer !is Boolean && !isJudgeWord(rawAnswer) ->
                if (stem.contains("__")) QuestionType.fill else QuestionType.essay
            options.isEmpty() || isJudgeOptions(options) || rawAnswer is Boolean -> QuestionType.judge
            answerLetters(rawAnswer).size > 1 -> QuestionType.multiple
            else -> QuestionType.single
        }

        val answer: List<String>
        if (type == QuestionType.judge) {
            if (options.isEmpty() || !isJudgeOptions(options)) {
                options = listOf(QOption("A", "正确"), QOption("B", "错误"))
            }
            answer = listOf(judgeAnswer(rawAnswer, options))
        } else if (type.isSubjective) {
            options = emptyList()
            answer = textAnswers(rawAnswer)
        } else {
            val keys = options.map { it.key }.toSet()
            answer = answerLetters(rawAnswer).filter { it in keys }
            if (answer.isEmpty()) return null
            if (answer.size > 1) type = QuestionType.multiple
        }

        return Question(
            id = id,
            type = type,
            stem = stem.trim(),
            options = options,
            answer = if (type.isSubjective) answer else answer.sorted(),
            explanation = str(d, "explanation", "analysis", "explain", "解析", "答案解析"),
            chapter = str(d, "chapter", "section", "category", "章节", "分类"),
            image = str(d, "image", "img", "picture", "图片"),
            topic = str(d, "topic", "knowledgePoint", "knowledge_point", "知识点", "考点")
        )
    }

    /** 填空 / 简答的文字答案：字符串为一条，数组按空的顺序保留 */
    private fun textAnswers(raw: Any?): List<String> {
        val items = when (raw) {
            null -> emptyList()
            is JSONArray -> (0 until raw.length()).map { raw.opt(it) }
            else -> listOf(raw)
        }
        return items.filter { it != null && it != JSONObject.NULL }.map { it.toString().trim() }.filter { it.isNotEmpty() }
    }

    /** 没有选项时，判断答案是否像判断题（对 / 错 / A / B …） */
    private fun isJudgeWord(raw: Any?): Boolean = raw != null && raw.toString().trim().lowercase() in setOf(
        "正确", "对", "√", "✓", "是", "true", "t", "yes", "y", "right",
        "错误", "错", "×", "✗", "否", "false", "f", "no", "n", "wrong", "x", "a", "b"
    )

    private fun parseOptions(raw: Any?): List<QOption> {
        val out = mutableListOf<QOption>()
        when (raw) {
            is JSONArray -> for (i in 0 until raw.length()) {
                val def = letter(i)
                when (val item = raw.opt(i)) {
                    is String -> {
                        val (k, t) = splitPrefix(item)
                        out += QOption(k ?: def, t)
                    }
                    is JSONObject -> {
                        val k = str(item, "key", "label", "letter", "id")?.uppercase() ?: def
                        val t = str(item, "text", "content", "value", "title") ?: ""
                        out += QOption(k, t)
                    }
                    null -> {}
                    else -> out += QOption(def, item.toString())
                }
            }
            is JSONObject -> raw.keys().asSequence().sorted().forEach { k ->
                out += QOption(k.uppercase(), raw.opt(k)?.toString() ?: "")
            }
        }
        return out
    }

    private fun splitPrefix(s: String): Pair<String?, String> {
        val t = s.trim()
        if (t.length >= 2) {
            val c = t[0]
            if (c in 'A'..'Z' || c in 'a'..'z') {
                if (t[1] in ".．、:：)） ") return c.uppercase() to t.substring(2).trim()
            }
        }
        return null to t
    }

    private fun isJudgeOptions(o: List<QOption>): Boolean =
        o.size == 2 && (o[0].text.trim() in positives || o[1].text.trim() in positives)

    private fun answerLetters(raw: Any?): List<String> {
        val s = when (raw) {
            null, JSONObject.NULL -> return emptyList()
            is JSONArray -> (0 until raw.length()).joinToString(",") { raw.opt(it).toString() }
            is Int -> return listOf(letter(raw))
            else -> raw.toString()
        }
        return s.uppercase().filter { it in 'A'..'Z' }.map { it.toString() }.distinct()
    }

    private fun judgeAnswer(raw: Any?, options: List<QOption>): String {
        val pos = options.firstOrNull { it.text in positives }?.key ?: "A"
        val neg = options.firstOrNull { it.key != pos }?.key ?: "B"
        if (raw is Boolean) return if (raw) pos else neg
        val s = (raw ?: "").toString().trim()
        val l = s.lowercase()
        if (l in setOf("正确", "对", "√", "✓", "是", "true", "t", "yes", "y", "1", "right")) return pos
        if (l in setOf("错误", "错", "×", "✗", "否", "false", "f", "no", "n", "0", "wrong", "x")) return neg
        val up = s.uppercase()
        if (options.any { it.key == up }) return up
        return pos
    }

    private fun letter(i: Int): String = if (i in 0..25) ('A' + i).toString() else "${i + 1}"

    private fun str(o: JSONObject, vararg keys: String): String? {
        for (k in keys) {
            if (!o.has(k) || o.isNull(k)) continue
            val v = o.opt(k)
            if (v is String) {
                if (v.isNotBlank()) return v.trim()
            } else if (v is Number || v is Boolean) {
                return v.toString()
            }
        }
        return null
    }
}
