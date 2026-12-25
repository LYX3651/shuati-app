# 刷题 · Shuati

把自己的题库放进手机，离线练习、整理错题、做限时模拟考试。想弄懂某道题时，可以接入自己的 AI 服务，对照原选项追问。

**无需注册账号，基础练习无需联网。** 支持 iOS 和 Android，题库及全局备份可跨版本导入。

[下载安装包](https://github.com/LYX3651/shuati-app/releases) · [示例题库](examples/bank.json) · [本地构建](docs/BUILD.md) · [参与贡献](CONTRIBUTING.md) · [GPL-3.0-only](LICENSE)

## 45 秒认识刷题 · Practice Reimagined

<p align="center">
  <a href="https://github.com/LYX3651/shuati-app/releases/download/promo-v1/Shuati-ZH.mp4"><img src="docs/images/promo-zh.jpg" width="32%" alt="下载中文宣传片：重新定义刷题"></a>
  &nbsp;
  <a href="https://github.com/LYX3651/shuati-app/releases/download/promo-v1/Shuati-EN.mp4"><img src="docs/images/promo-en.jpg" width="32%" alt="Download the English trailer: Practice Reimagined"></a>
</p>

<p align="center">
  <a href="https://github.com/LYX3651/shuati-app/releases/download/promo-v1/Shuati-ZH.mp4">中文原片 · 124 MB</a> &nbsp; · &nbsp;
  <a href="https://github.com/LYX3651/shuati-app/releases/download/promo-v1/Shuati-EN.mp4">English trailer · 122 MB</a>
</p>

## 应用截图

<p align="center">
  <img src="docs/images/home.png" width="30%" alt="学习首页：本周练习、错题和各题库进度">
  <img src="docs/images/essay.png" width="30%" alt="简答题：核对参考答案、标记掌握情况和打开 AI 讲解">
  <img src="docs/images/exam.png" width="30%" alt="模拟考试：设置题库、时长、题量和选项顺序">
</p>

<p align="center"><sub>iOS 液态玻璃版 · 模拟器截图，使用测试数据</sub></p>

## 选择版本

当前版本 **0.3.11**。其他版本请到 [Releases](https://github.com/LYX3651/shuati-app/releases) 按平台选择。

| 版本 | 设备 | 安装包 |
| --- | --- | --- |
| 液态玻璃版 | iOS 26+ | [Shuati.ipa · 0.3.11](https://github.com/LYX3651/shuati-app/releases/tag/ios-build-24-alt) |
| 兼容版 | iOS 14+ | [ShuatiLite.ipa · 0.3.11](https://github.com/LYX3651/shuati-app/releases/tag/ios-build-24-alt) |
| 安卓版 | Android 7.0+ | [Shuati.apk · 0.3.11](https://github.com/LYX3651/shuati-app/releases/tag/android-build-18-1) |

IPA 未签名，需要自行签名后安装。两个 iOS 版有独立的包标识和本地数据，可同时安装。Android 使用发布密钥签名。**源码和安装包分别发布**，请以对应发布页的提交为准，见[更新记录](CHANGELOG.md)。

## 第一次使用

1. **先试做一道题。** 首次启动已有示例题库。也可以[下载五道月球题](https://raw.githubusercontent.com/LYX3651/shuati-app/main/examples/bank.json)，保存为 JSON 后从首页导入。
2. **选择练习方式。** 顺序练习会记住进度；也能按章节、随机或只做未答题。单选、多选和判断题自动判分，填空与简答题先自行回忆，再对照参考答案自评。
3. **复习或模拟考试。** 错题按题库归类，连续答对达到设定次数后移出。在题库中选择「错题随机练习」，即可打乱当前错题顺序，每轮不重复，不改变顺序练习进度。考试支持按知识点抽题、打乱选项和限时交卷，报告展示薄弱章节、用时和历次成绩。桌面小组件可查看今日练习与题库进度。

### 使用日志

打开「设置 → 使用日志」，顶部概览显示全部保留记录的作答次数、正确率、总思考时长和 AI 提问次数。正确率只统计已评分的作答。下方卡片按最近活动日期分组，点按可展开完整记录，查看参考答案、累计正误次数、原始记录时间及每次 AI 操作的时间。

- 可按题库、题号、题干、所选或参考答案搜索，或筛选「答对」「答错」「问过 AI」。搜索和筛选只影响下方列表。
- 右上角「…」提供记录说明与清空入口。清空需再次确认，范围是全部日志，不限于筛选结果。

- 每次提交分别记录，自评题按「已掌握 / 未掌握」计入统计。只看答案和考试未作答不会增加答错次数。考试日志按当时显示的顺序记录选项。
- 思考用时只累计题目在前台可见的时间，来回切题可以累加。自评题计到揭晓答案，考试题计到最后一次选择；考试总倒计时不因切到后台而暂停。
- 单题 AI 讲解区分请求、重新生成、追问和查看缓存；只读缓存不算提问，发起请求不代表模型一定成功回复。整卷分析不归入每道题。
- 日志从 0.3.5 开始记录，次数沿用已有统计，不推算旧记录。保留最近 5,000 条，清空日志不影响统计。重置做题记录或删除题库也会清除对应日志。

### 总结今日收获

在首页或「使用日志」点「总结今日收获」，选择今天练过的题库和本次 AI 服务商。这里的选择不会改变默认服务商。没有可用接口时，先在「设置 → AI 讲解接口」添加。

- **先看范围，再确认发送。** 按设备本地日期和题库 ID 筛选保留的日志，以原始记录时间为准。昨天做过、今天仅追加追问的记录不会跨天移入。重复作答全部参与分析，复习清单按题去重。
- **此功能会大幅消耗 Token，请谨慎选择。** 弹窗显示题数、记录数、目标接口和预计请求次数。确认后才发送；题量大时会分批分析再汇总。重新生成会再次发送并可能计费。
- **按约 30 分钟安排复习。** 先用 5 分钟读收获和薄弱知识点，剩余 25 分钟优先回顾易错、未答或耗时长的题。题数上限按不同题目数的平方根向上取整，最多 12 题，再按每题预计 2–6 分钟缩减。点「回顾答案」可核对作答和参考答案。实际耗时因人而异。

### iOS 灵动岛与锁屏

在「设置 → 灵动岛与锁屏实时活动」开关。iOS 16.1 及以上、系统允许实时活动时，会显示今日做题数量，练习或考试时显示当前进度。切换到其他 App 后，在支持的机型上轻点灵动岛即可返回；没有灵动岛的设备可从锁屏实时活动返回。系统可能收起或结束活动。退出进程后重新打开不保证恢复到原来的临时会话。

### 可选：AI 讲解

1. 进入「设置 → AI 讲解接口 → 添加服务商」，使用预设或填写显示名称、兼容 Chat Completions 的 API 地址、模型名和 Key。可先「测试连接」，再「保存并启用」。
2. 在「我的服务商」点按任意一行切换，勾选的是当前接口。可以给同一家服务商的不同模型或账号分别命名。点铅笔编辑或删除，修改 API 地址后需重新填写 Key。
3. 切换对新请求生效，不会重写已有缓存。想用新模型重新讲解同一题，可点重新生成。温度、系统提示词与联网搜索设置共用。

讲解支持流式回复、追问、数学公式、代码与表格。旧版的单个接口会自动保留；要把多套接口和当前选择一起迁移，请在两台设备使用 0.3.10 或更高版本。

从 0.3.3 起，单题讲解显示完整选项，区分正确项、错选和多选漏选。进入讲解页会自动收藏该题，重复打开不改变原收藏时间。整卷分析不会批量收藏。

> **数据与隐私**：使用 AI 会把相应题目或考试信息发送到配置的服务。从 0.3.4 起，当已配置 AI 或搜索 Key 时，全局备份会要求设置密码，加密全部设置。题库和学习记录仍可读取，备份不是分享题库的文件。提交问题时请用自制的最小示例。详见[数据说明](docs/PRIVACY.md)。

## 换设备与备份

在「设置 → 导出全局备份」保存 ZIP。没有配置 Key 时可直接导出；有 Key 时，设置至少 8 位的备份密码并再次确认。请将密码与备份分开保存，忘记密码后无法解锁。

在新设备安装 0.3.4 或更高版本，选择「从备份恢复」，输入密码并核对摘要后再确认替换。新版仍可读取早期的未加密备份。建议重新导出，旧文件不会自动加密。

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
