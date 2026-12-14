import Foundation

/// 首次启动时内置的示例题库，导入正式题库后可在设置中删除
enum SampleBank {
    static let json = """
    {
      "id": "sample-bank",
      "title": "示例题库 · 新手引导",
      "subtitle": "体验刷题、错题本、收藏与 AI 讲解",
      "questions": [
        {"id": "1", "type": "single", "chapter": "第一章 软件使用",
         "stem": "在本应用中，答错的题目会被自动加入到哪里？",
         "options": ["A. 收藏夹", "B. 错题本", "C. 回收站", "D. 不会保存"],
         "answer": "B",
         "explanation": "答错的题目会自动进入错题本，可以在「错题本」页面集中练习。"},
        {"id": "2", "type": "multiple", "chapter": "第一章 软件使用",
         "stem": "以下哪些是本应用支持的练习模式？",
         "options": ["A. 顺序练习", "B. 随机练习", "C. 错题练习", "D. 收藏练习"],
         "answer": "ABCD",
         "explanation": "四种模式都支持，另外还有章节练习和背题模式。"},
        {"id": "3", "type": "judge", "chapter": "第一章 软件使用",
         "stem": "使用 AI 讲解功能前，需要先在设置中填写自己的 API 地址、密钥和模型名称。",
         "answer": "正确",
         "explanation": "AI 讲解使用你自己的 API，支持所有 OpenAI 兼容接口。"},
        {"id": "4", "type": "single", "chapter": "第一章 软件使用",
         "stem": "导入题库时，应该选择哪种格式的文件？",
         "options": ["A. .zip 或 .json", "B. .docx", "C. .mp3", "D. .exe"],
         "answer": "A",
         "explanation": "题库以 zip 压缩包（内含 bank.json 和图片）或单独的 json 文件导入。"},
        {"id": "5", "type": "judge", "chapter": "第一章 软件使用",
         "stem": "错题在连续答对设定次数后，可以自动移出错题本。",
         "answer": true,
         "explanation": "默认连续答对 2 次后移出，可在设置中修改或关闭。"},
        {"id": "6", "type": "single", "chapter": "第二章 常识",
         "stem": "光在真空中的传播速度约为多少？",
         "options": ["A. 3×10⁵ m/s", "B. 3×10⁸ m/s", "C. 3×10¹⁰ m/s", "D. 340 m/s"],
         "answer": "B",
         "explanation": "光速约为 3×10⁸ m/s，340 m/s 是声音在空气中的速度。"},
        {"id": "7", "type": "single", "chapter": "第二章 常识",
         "stem": "我国第一部纪传体通史是？",
         "options": ["A. 《汉书》", "B. 《资治通鉴》", "C. 《史记》", "D. 《春秋》"],
         "answer": "C",
         "explanation": "《史记》由司马迁所著，是第一部纪传体通史；《汉书》是第一部纪传体断代史；《资治通鉴》是编年体通史。"},
        {"id": "8", "type": "multiple", "chapter": "第二章 常识",
         "stem": "下列属于可再生能源的有？",
         "options": ["A. 太阳能", "B. 煤炭", "C. 风能", "D. 水能"],
         "answer": ["A", "C", "D"],
         "explanation": "太阳能、风能、水能都可再生；煤炭属于化石能源，不可再生。"},
        {"id": "9", "type": "judge", "chapter": "第二章 常识",
         "stem": "地球自转的方向是自东向西。",
         "answer": "错误",
         "explanation": "地球自西向东自转，所以太阳东升西落。"},
        {"id": "10", "type": "single", "chapter": "第二章 常识",
         "stem": "水的化学式是？",
         "options": ["A. CO₂", "B. H₂O₂", "C. H₂O", "D. NaCl"],
         "answer": "C",
         "explanation": "水由两个氢原子和一个氧原子组成，化学式为 H₂O。"}
      ]
    }
    """
}
