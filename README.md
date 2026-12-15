# 刷题 App（iOS / Android）

一个刷题应用，支持客观题以及填空、简答题，包含三个版本：

| 版本 | 安装包 | 系统要求 | 界面 |
|---|---|---|---|
| 液态玻璃版 | `Shuati.ipa` | iOS 26+ | Liquid Glass、动态极光背景、彩纸/抖动动画、合成音效 |
| 兼容版 | `ShuatiLite.ipa` | iOS 14+ | 原生列表风格，功能完整 |
| 安卓版 | `Shuati.apk` | Android 7.0+ | 玻璃拟态卡片、流动背景、彩纸/抖动动画、合成音效 |

两个 iOS 版本可同时安装（Bundle ID 不同），共用同一套核心代码（`Shared/`）。安卓版在 `android/` 下（Kotlin + Jetpack Compose），功能与 iOS 版一致，题库 zip 通用。

## 功能

- **刷题**：顺序练习（自动记住进度）、随机练习、章节练习、未做题目、背题模式
- **题型**：单选、多选、判断、填空、简答（v0.3.0）。填空题和简答题自动进入背题模式：先看题，点「查看答案」后核对，再自评「掌握了 / 没掌握」
- **背题模式**：默认只显示题目，点「查看答案」后显示答案和解析
- **错题本 / 收藏按题库分开**（v0.3.0）：先选题库，再查看和练习
- **桌面小组件**（v0.3.0）：今日刷题（题数、正确率、连续天数、近 7 天）和题库进度；iOS 16+ 另有锁屏小组件
- **全局备份**（v0.3.0）：在设置中导出 / 恢复全部题库、学习记录、考试记录和设置（含 API Key），三个版本互通
- **错题本**：答错自动加入；连续答对 N 次自动移出（可设置）；错题练习 / 乱序练习
- **收藏**：任意题目一键收藏；收藏练习
- **AI 讲解**：使用你自己的 API（OpenAI 兼容接口：DeepSeek、通义千问、Kimi、智谱、硅基流动、豆包、OpenAI、Claude 等），流式输出、可追问、结果本地缓存
- **AI 联网搜索**（v0.2.0）：AI 通过工具调用自行决定是否搜索 / 阅读网页，支持博查、智谱 Web Search、Tavily（需填写搜索 Key）
- **富文本**（v0.2.0）：AI 回复中的数学公式（KaTeX）、表格、代码块正确排版，渲染页面在 `web/`，iOS 与安卓共用
- **高刷**（v0.2.0）：iOS 开启 ProMotion 120Hz，安卓自动选择最高刷新率
- **考试模式**（v0.2.1）：按知识点分层抽题、打乱选项、5–10 分钟限时；交卷后给出得分、知识点正确率、薄弱点、复习建议与成绩趋势，可让 AI 深度分析
- **性能**（v0.2.1）：统计缓存、合并保存、图片缓存、背景降帧（可在设置关闭动态背景）
- **答题卡**、本轮结算、重做本轮错题
- **数据统计**：正确率、今日做题数、连续打卡天数、近 7 天柱状图
- **一键导入**：`.zip` / `.json`，可从「文件」、微信、QQ 中「用其他应用打开」直接导入
- 音效（运行时合成，无需音频文件）+ 触感反馈，均可关闭

## 目录结构

```
Shared/      两个版本共用：模型、题库解析、ZIP 解压、存储、AI 客户端、音效
App/         液态玻璃版界面（iOS 26，SwiftUI）
Lite/        兼容版界面（iOS 14，SwiftUI）
Widget/      iOS 桌面小组件扩展（两个版本共用）
WidgetShared/ 小组件与主应用共用的数据和界面
Resources/   图标等资源
android/     安卓版（Kotlin + Jetpack Compose）
tools/       题库转换脚本（PDF → bank.json → zip）
project.yml  XcodeGen 工程描述
.github/workflows/build-ipa.yml  云端打包 IPA
.github/workflows/build-apk.yml  云端打包 APK
```

## 打包 IPA

本项目在 GitHub Actions 的 macOS 26 / Xcode 26 环境中自动构建（Windows 无法直接编译 iOS 应用）：

1. 推送到 GitHub 仓库的 `main` 分支（或在 Actions 页面手动运行 *Build IPA*）
2. 构建完成后，在仓库的 **Releases → latest** 下载 `Shuati.ipa` 和 `ShuatiLite.ipa`（Actions 运行页面的 Artifacts 里也有）

生成的 IPA **未签名**，安装方式任选其一：
- 爱思助手 / Sideloadly / AltStore：用自己的 Apple ID 签名安装（免费账号 7 天需重签）
- TrollStore（支持的系统版本）：直接安装，永久有效
- 有开发者账号：用 Xcode 或第三方签名工具重签

本地有 Mac 时也可以：`brew install xcodegen && xcodegen generate`，然后用 Xcode 打开 `Shuati.xcodeproj` 运行。

## 打包 APK（安卓）

修改 `android/` 后推送到 `main` 会自动运行 *Build APK*，完成后在 **Releases → android-latest** 下载 `Shuati.apk`，直接安装即可（需允许"安装未知来源应用"）。

APK 使用固定的发布密钥签名，后续版本可直接覆盖安装、数据保留。密钥保存在仓库 Secrets（`KEYSTORE_B64`、`KEYSTORE_PASSWORD`）中，本地副本在 `android/signing/`（已加入 .gitignore，请妥善备份；丢失后新版本将无法覆盖安装旧版本）。

## 题库格式

zip 内放一个 `bank.json`，可选 `images/` 目录：

```json
{
  "id": "my-bank",
  "title": "题库名称",
  "questions": [
    {"id": "1", "type": "single", "chapter": "第一章", "stem": "题干",
     "options": ["A. 选项一", "B. 选项二", "C. 选项三", "D. 选项四"],
     "answer": "B", "explanation": "解析（可选）", "image": "images/1.png"},
    {"id": "2", "type": "multiple", "stem": "多选题", "options": ["A. 甲", "B. 乙", "C. 丙"], "answer": "AC"},
    {"id": "3", "type": "judge", "stem": "判断题", "answer": "正确"},
    {"id": "4", "type": "fill", "stem": "第一空____，第二空____", "answer": ["甲", "乙"]},
    {"id": "5", "type": "essay", "stem": "简答题", "answer": "参考答案"}
  ]
}
```

- 同一个 `id` 的题库重复导入会覆盖更新，做题记录、错题、收藏按题目 `id` 保留
- 填空题的空写成 `____`，多个空时 `answer` 用数组按顺序写；简答题的 `answer` 写参考答案
- 完整的转换规范见 `docs/题库转换提示词.md`
- 解析器比较宽松：`answer` 可写 `"AC"`、`["A","C"]`、`"A,C"`；判断题可写 `正确/错误`、`对/错`、`true/false`

## 全局备份格式

备份是一个 ZIP：`backup.json`（清单）、`settings.json`、`userdata.json`、`exams.json`、`banks/<序号>/bank.json` 及图片，日期一律为毫秒时间戳。iOS 的实现在 `Shared/Backup.swift`，安卓在 `data/Backup.kt`，改动时两边要同步。备份含 API Key 明文。

## iOS 小组件说明

侧载签名通常不保留 App Group，所以小组件不用共享目录取数据：主应用更新数据时短暂监听 `127.0.0.1`，小组件刷新时取走快照并缓存。签名时不要勾选「移除插件 / 扩展」，安装后先打开一次 App，再添加小组件。

## 转换 PDF 题库

```powershell
pip install pymupdf
python tools/pdf2bank.py 题库.pdf --title 题库名称
```

输出在 PDF 同目录的 `banks_out/题库名称/` 下（`bank.json` + 可直接导入的 `.zip`），并列出无法识别的题目。
已经手工整理好的 `bank.json` 可以用 `python tools/pack_bank.py bank.json` 校验并打包。
