import Foundation

enum FormatHelp {
    static let text = """
    ## 如何导入题库
    - 在首页点击右上角导入按钮，选择 .zip 或 .json 文件
    - 也可以在「文件」App、微信、QQ 中选择文件，点「用其他应用打开」→ 选择本应用
    - 同一个题库重复导入会自动覆盖更新，做题记录不会丢失

    ## 压缩包结构
    - bank.json：题库文件（必需）
    - images/：题目图片（可选），在题目中用 "image": "images/1.png" 引用

    ## 需要演算的题库
    - 在题库最外层、与 questions 同级写 "requiresCalculation": true，才可在支持演算的客户端使用手写草稿与公式键盘。
    - 普通题库写 false 或省略。请勿加引号包住 true、用数字 1 替代或放进单题。旧题库默认关闭。
    - 更新已有题库时，保留题库和题目的 id，修改声明后重新导入即可。

    ## 支持的题型
    - single：单选题
    - multiple：多选题
    - judge：判断题（答案写 正确/错误、对/错 或 true/false）
    - fill：填空题（题干用 ____ 表示空；多个空时答案写成数组，按顺序排列）
    - essay：简答题（answer 写参考答案）
    - 填空题和简答题会自动进入背题模式：先看题，点「查看答案」再核对

    ## bank.json 示例
    """

    static let example = """
    {
      "id": "my-bank",
      "title": "题库名称",
      "subtitle": "副标题（可选）",
      "requiresCalculation": false,
      "questions": [
        {
          "id": "1",
          "type": "single",
          "chapter": "第一章",
          "stem": "题干内容",
          "options": ["A. 选项一", "B. 选项二",
                      "C. 选项三", "D. 选项四"],
          "answer": "B",
          "explanation": "解析（可选）"
        },
        {
          "id": "2",
          "type": "multiple",
          "stem": "多选题题干",
          "options": ["A. 甲", "B. 乙", "C. 丙"],
          "answer": "AC"
        },
        {
          "id": "3",
          "type": "judge",
          "stem": "判断题题干",
          "answer": "正确"
        },
        {
          "id": "4",
          "type": "fill",
          "stem": "题干中的第一空____，第二空____。",
          "answer": ["第一空答案", "第二空答案"]
        },
        {
          "id": "5",
          "type": "essay",
          "stem": "简答题题干",
          "answer": "参考答案，可以分点书写"
        }
      ]
    }
    """
}
