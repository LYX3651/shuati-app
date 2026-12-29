package com.shuati.app.data

import kotlinx.serialization.Serializable

@Serializable
enum class QuestionType(val title: String, val short: String) {
    single("单选题", "单选"),
    multiple("多选题", "多选"),
    judge("判断题", "判断"),
    fill("填空题", "填空"),
    essay("简答题", "简答");

    /** 主观题：无法自动判分，按背题方式练习 */
    val isSubjective: Boolean get() = this == fill || this == essay
}

@Serializable
data class QOption(val key: String, val text: String)

@Serializable
data class Question(
    val id: String,
    val type: QuestionType,
    val stem: String,
    val options: List<QOption> = emptyList(),
    val answer: List<String>,
    val explanation: String? = null,
    val chapter: String? = null,
    val image: String? = null,
    val topic: String? = null
) {
    val answerDisplay: String
        get() = when (type) {
            QuestionType.essay -> answer.joinToString("\n")
            QuestionType.fill -> if (answer.size > 1) answer.mapIndexed { i, s -> "(${i + 1}) $s" }.joinToString("\n") else answer.firstOrNull().orEmpty()
            else -> display(answer)
        }

    /** 主观题参考答案（缺失时给出提示） */
    val referenceAnswer: String get() = answerDisplay.ifEmpty { "题库没有提供参考答案，可以使用 AI 讲解" }

    fun display(keys: List<String>): String {
        if (keys.isEmpty()) return "未作答"
        if (type == QuestionType.judge) {
            val t = options.filter { keys.contains(it.key) }.map { it.text }
            if (t.isNotEmpty()) return t.joinToString("、")
        }
        return keys.sorted().joinToString("")
    }

    fun isCorrect(keys: Collection<String>): Boolean = keys.toSet() == answer.toSet()
}

@Serializable
data class QuestionBank(
    val id: String,
    val title: String,
    val subtitle: String? = null,
    val importedAt: Long = 0,
    val questions: List<Question>,
    val requiresCalculation: Boolean = false
) {
    val chapters: List<String>
        get() = questions.mapNotNull { it.chapter?.takeIf { c -> c.isNotBlank() } }.distinct()
}

data class QRef(val bankId: String, val questionId: String) {
    val key: String get() = "$bankId::$questionId"

    companion object {
        fun fromKey(key: String): QRef? {
            val i = key.indexOf("::")
            if (i < 0) return null
            return QRef(key.substring(0, i), key.substring(i + 2))
        }
    }
}

@Serializable
data class AnswerRecord(
    val selected: List<String>,
    val correct: Boolean,
    val date: Long,
    val attempts: Int,
    val correctCount: Int,
    val memory: MemorySlot? = null
)

@Serializable
data class WrongEntry(
    val wrongCount: Int,
    val streak: Int,
    val lastWrong: Long,
    val lastSelected: List<String> = emptyList()
)

@Serializable
data class UserData(
    val records: Map<String, AnswerRecord> = emptyMap(),
    val wrong: Map<String, WrongEntry> = emptyMap(),
    val favorites: Map<String, Long> = emptyMap(),
    val aiCache: Map<String, String> = emptyMap(),
    val sequence: Map<String, Int> = emptyMap(),
    val daily: Map<String, Int> = emptyMap(),
    val dailyCorrect: Map<String, Int> = emptyMap(),
    val studyLog: List<StudyLogEntry> = emptyList(),
    /** 每日在答题、考试、背题界面的前台时长（毫秒），key 同 daily */
    val studyMs: Map<String, Long> = emptyMap()
)

/** 错题本 / 收藏按题库分组后的一项 */
data class BankGroup(val bankId: String, val title: String, val count: Int)

data class BankStats(
    val total: Int,
    val answered: Int,
    val correct: Int,
    val wrongBook: Int,
    val favorites: Int
) {
    val accuracy: Float get() = if (answered == 0) 0f else correct.toFloat() / answered
    val progress: Float get() = if (total == 0) 0f else answered.toFloat() / total
}

sealed class QuizMode(val title: String) {
    data object Sequential : QuizMode("顺序练习")
    data object Random : QuizMode("随机练习")
    data class Chapter(val name: String) : QuizMode(name)
    data class ByType(val type: QuestionType) : QuizMode(type.title + "专项")
    data object Wrong : QuizMode("错题练习")
    data object RandomWrong : QuizMode("错题随机练习")
    data object Favorites : QuizMode("收藏练习")
    data object Memory : QuizMode("记忆复习")
    data object Custom : QuizMode("专项练习")
}

enum class OptionState { Normal, Selected, Correct, Wrong, Missed }

data class ImportNotice(val success: Boolean, val title: String, val message: String, val id: Long = System.nanoTime())
