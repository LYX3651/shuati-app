package com.shuati.app.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** 一次练习会话 */
class QuizSession(
    val title: String,
    val mode: QuizMode,
    val bankId: String?,
    initialRefs: List<QRef>,
    startIndex: Int,
    val recite: Boolean,
    private val shuffleOptions: Boolean = false
) {
    var refs by mutableStateOf(initialRefs.filter { QuizStore.question(it) != null })
        private set
    private val shuffled = mutableMapOf<Int, ExamQuestion>()
    private fun prepareOptions(): List<Question> {
        shuffled.clear()
        return refs.mapIndexed { i, ref ->
            val q = requireNotNull(QuizStore.question(ref))
            if (shuffleOptions && (q.type == QuestionType.single || q.type == QuestionType.multiple) && q.options.size in 2..26) {
                ExamSession.prepare(q, ref, true, requireChange = true).also { shuffled[i] = it }.question
            } else q
        }
    }

    fun originalLabel(key: String, i: Int) = if (results[i] == false) shuffled[i]?.keyMap?.get(key) else null
    fun teacherAnswer(i: Int) = answers[i]?.let { shuffled[i]?.originalKeys(it) ?: it }

    var questions by mutableStateOf(prepareOptions())
        private set

    val clock = StudyClock()
    private var persists = true
    private var _index by mutableIntStateOf(startIndex.coerceIn(0, (refs.size - 1).coerceAtLeast(0)))

    var index: Int
        get() = _index
        set(v) {
            _index = v
            if (persists && mode == QuizMode.Sequential && bankId != null) QuizStore.setSequenceIndex(v, bankId)
        }

    val pending = mutableStateMapOf<Int, Set<String>>()
    val results = mutableStateMapOf<Int, Boolean>()
    val answers = mutableStateMapOf<Int, List<String>>()

    /** 背题时已点开答案的题 */
    private val revealed = mutableStateMapOf<Int, Boolean>()

    val count get() = questions.size
    val current get() = questions[index]
    val currentRef get() = refs[index]
    val isFirst get() = index == 0
    val isLast get() = index >= count - 1

    fun question(i: Int) = questions[i]
    fun ref(i: Int) = refs[i]

    fun isAnswered(i: Int) = results.containsKey(i)
    val currentAnswered get() = isAnswered(index)

    /** 该题是否按背题方式练习：手动开启背题模式，或遇到填空题 / 简答题时自动开启 */
    fun isReciting(i: Int) = recite || questions[i].type.isSubjective
    val currentReciting get() = isReciting(index)
    /** 答案是否已显示：背题时需点「查看答案」，普通练习作答后显示 */
    fun isRevealed(i: Int) = isAnswered(i) || revealed.containsKey(i)
    fun reveal() {
        if (isRevealed(index)) return
        revealed[index] = true
        log(emptyList(), null)
    }

    private fun log(selected: List<String>, correct: Boolean?) {
        QuizStore.recordStudy(listOf(StudyAction(clock.logID(index), currentRef, current,
            if (recite) "背题 · " + mode.title else mode.title,
            selected = shuffled[index]?.originalKeys(selected) ?: selected, displayed = selected, correct = correct, durationMs = clock.finish(index))))
    }
    val currentPending: Set<String> get() = pending[index] ?: emptySet()

    val answeredCount get() = results.size
    val correctCount get() = results.values.count { it }
    val wrongCount get() = results.values.count { !it }
    val accuracy: Float get() = if (answeredCount == 0) 0f else correctCount.toFloat() / answeredCount
    val allAnswered get() = !recite && answeredCount >= count
    val progress: Float get() = if (count == 0) 0f else (index + 1f) / count

    val wrongRefsInSession: List<QRef>
        get() = results.filter { !it.value }.keys.sorted().map { refs[it] }

    fun optionState(key: String, i: Int = index): OptionState {
        val q = questions[i]
        val answered = isAnswered(i)
        if (isRevealed(i)) {
            val mine = answers[i] ?: emptyList()
            if (key in q.answer) {
                if (!answered) return OptionState.Correct
                return if (key in mine) OptionState.Correct else OptionState.Missed
            }
            return if (key in mine) OptionState.Wrong else OptionState.Normal
        }
        return if (key in (pending[i] ?: emptySet())) OptionState.Selected else OptionState.Normal
    }

    /** 单选/判断直接提交返回结果；多选切换选择返回 null */
    fun tapOption(key: String): Boolean? {
        if (currentAnswered || currentReciting) return null
        return when (current.type) {
            QuestionType.fill, QuestionType.essay -> null
            QuestionType.single, QuestionType.judge -> submit(listOf(key))
            QuestionType.multiple -> {
                val s = currentPending
                pending[index] = if (key in s) s - key else s + key
                null
            }
        }
    }

    fun submitPending(): Boolean? {
        if (currentAnswered || currentReciting) return null
        val keys = currentPending.sorted()
        if (keys.isEmpty()) return null
        return submit(keys)
    }

    /** 主观题看完答案后的自我评价：掌握记为答对，没掌握加入错题本 */
    fun selfRate(mastered: Boolean): Boolean? {
        if (!current.type.isSubjective || currentAnswered) return null
        revealed[index] = true
        answers[index] = emptyList()
        results[index] = mastered
        log(emptyList(), mastered)
        return mastered
    }

    private fun submit(keys: List<String>): Boolean {
        val ok = current.isCorrect(keys)
        answers[index] = keys
        results[index] = ok
        log(keys, ok)
        return ok
    }

    fun next(): Boolean {
        if (index >= count - 1) return false
        index += 1
        return true
    }

    fun previous(): Boolean {
        if (index <= 0) return false
        index -= 1
        return true
    }

    fun jump(i: Int) {
        if (i in 0 until count) index = i
    }

    fun restart(newRefs: List<QRef>) {
        val valid = newRefs.filter { QuizStore.question(it) != null }
        if (valid.isEmpty()) return
        clock.reset()
        persists = false
        pending.clear(); results.clear(); answers.clear(); revealed.clear()
        refs = valid
        questions = prepareOptions()
        _index = 0
    }
}
