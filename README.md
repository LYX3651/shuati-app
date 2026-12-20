# 刷题 · Shuati

把自己的题库放进手机，离线练习、整理错题、做限时模拟考试。想弄懂某道题时，可以接入自己的 AI 服务，对照原选项追问。

**无需注册账号，基础练习无需联网。** 支持 iOS 和 Android，题库及全局备份可跨版本导入。

[下载安装包](https://github.com/LYX3651/shuati-app/releases) · [示例题库](examples/bank.json) · [本地构建](docs/BUILD.md) · [参与贡献](CONTRIBUTING.md) · [GPL-3.0-only](LICENSE)

<p align="center">
  <img src="docs/images/home.png" width="30%" alt="学习首页：本周练习、错题和各题库进度">
  <img src="docs/images/essay.png" width="30%" alt="简答题：核对参考答案、标记掌握情况和打开 AI 讲解">
  <img src="docs/images/exam.png" width="30%" alt="模拟考试：设置题库、时长、题量和选项顺序">
</p>

<p align="center"><sub>iOS 液态玻璃版 · 模拟器截图，使用测试数据</sub></p>

## 选择版本

下表是首次开源时的可用安装包。后续版本请到 [Releases](https://github.com/LYX3651/shuati-app/releases) 按平台选择。

| 版本 | 设备 | 安装包 |
| --- | --- | --- |
| 液态玻璃版 | iOS 26+ | [Shuati.ipa · 0.3.2](https://github.com/LYX3651/shuati-app/releases/tag/latest) |
| 兼容版 | iOS 14+ | [ShuatiLite.ipa · 0.3.2](https://github.com/LYX3651/shuati-app/releases/tag/latest) |
| 安卓版 | Android 7.0+ | [Shuati.apk · 0.3.3](https://github.com/LYX3651/shuati-app/releases/tag/android-latest) |

IPA 未签名，需要自行签名后安装。两个 iOS 版有独立的包标识和本地数据，可同时安装。Android 使用发布密钥签名。**源码和安装包分别发布**，请以对应发布页的提交为准，见[更新记录](CHANGELOG.md)。

## 第一次使用

1. **先试做一道题。** 首次启动已有示例题库。也可以[下载五道月球题](https://raw.githubusercontent.com/LYX3651/shuati-app/main/examples/bank.json)，保存为 JSON 后从首页导入。
2. **选择练习方式。** 顺序练习会记住进度；也能按章节、随机或只做未答题。单选、多选和判断题自动判分，填空与简答题先自行回忆，再对照参考答案自评。
3. **复习或模拟考试。** 错题按题库归类，连续答对达到设定次数后移出。考试支持按知识点抽题、打乱选项和限时交卷，报告展示薄弱章节、用时和历次成绩。桌面小组件可查看今日练习与题库进度。

### 可选：AI 讲解

在「设置 → AI 讲解接口」填写兼容 Chat Completions 的接口地址、模型名和自己的 Key。讲解支持流式回复、追问、数学公式、代码与表格，首轮结果缓存在本机。联网搜索可单独配置或关闭。

从 0.3.3 起，单题讲解显示完整选项，区分正确项、错选和多选漏选。进入讲解页会自动收藏该题，重复打开不改变原收藏时间。整卷分析不会批量收藏。

> **数据与隐私**：使用 AI 会把相应题目或考试信息发送到配置的服务。全局备份包含明文 API Key、题库和学习记录，不是分享题库的文件。提交问题时请用自制的最小示例。详见[数据说明](docs/PRIVACY.md)。

## 如何制作题库

纯文字题库只需一份 UTF-8 JSON。以下内容即可直接导入：

```json
{
  "id": "my-first-bank",
  "title": "我的第一份题库",
  "questions": [
    {
      "id": "1",
      "type": "single",
      "stem": "一小时有多少分钟？",
      "options": ["A. 30", "B. 60", "C. 90"],
      "answer": "B"
    }
  ]
}
```

- 多选答案可写 `"AC"`，判断题可写 `"正确"` 或 `"错误"`，填空用 `____` 标出各空，按顺序给出答案数组。参见[五种题型](examples/bank.json)和[题库转换提示词](docs/题库转换提示词.md)。
- 相同题库 ID 会更新原题库。学习记录按题库与题目的 ID 关联，更新时保持 ID 稳定，新建题库则换一个 ID。
- 图片放进与 `bank.json` 同级的 `images/`，在题目中写 `"image": "images/1.png"`。运行以下命令校验并生成 ZIP（Python 3.10+，仅标准库）：

```sh
python tools/pack_bank.py examples/bank.json moon.zip
```

工具会打包整个 `images/`，校验有提示时仍可能输出 ZIP，分享前请核对报告和文件内容。PDF 文本提取、图标生成和两端编译见[开发指南](docs/BUILD.md)。

## 源码导航

| 位置 | 内容 |
| --- | --- |
| [App](App/) · [Lite](Lite/) · [Shared](Shared/) | 两套 SwiftUI 界面与共用的题库、练习、考试、存储和 AI 逻辑 |
| [Widget](Widget/) · [WidgetShared](WidgetShared/) | iOS 小组件及统计快照 |
| [android](android/) | Kotlin、Jetpack Compose 和原生小组件 |
| [web](web/) | 两端共用的离线 Markdown 与公式渲染器 |
| [tools](tools/) · [UITests](UITests/) | 题库工具与 iOS 界面测试 |

欢迎[报告问题或提出建议](https://github.com/LYX3651/shuati-app/issues/new/choose)。涉及隐私或安全问题，请走[私密报告渠道](SECURITY.md)。

## 许可

Copyright © 2026 LYX3651 and contributors. 自有代码按 [GNU GPL 第 3 版](LICENSE)（仅此版本，`GPL-3.0-only`）发布，不提供担保。分发修改后的程序时须遵循该许可并按要求提供对应源码。第三方资源与工具沿用[各自许可](THIRD_PARTY_NOTICES.md)。
