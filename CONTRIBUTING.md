# 参与刷题 · Shuati

欢迎改进题库兼容性、练习体验、辅助功能、测试和文档。第一次贡献可以从[示例题库](examples/bank.json)开始，不需要 AI Key 或发布签名。

## 提交前

1. 先查找现有 [Issues](https://github.com/LYX3651/shuati-app/issues)。大范围改动先说清楚使用场景、预期结果和影响平台。安全问题走[私密渠道](SECURITY.md)。
2. Fork 后从最新 `main` 新建分支。每个 PR 聚焦一件事，沿用附近代码风格，不把生成文件或无关的格式化带进来。构建环境见[开发指南](docs/BUILD.md)。
3. 使用自制、可公开的小题库测试。不要提交真实备份、个人资料、未授权试卷、导出的对话、Key、签名文件或本机路径。提交前检查 `git diff --cached` 和 `git diff --cached --check`。
4. PR 写清“原来如何、现在如何、怎样验证”。列出实际运行的检查及未覆盖的平台。界面修改附使用测试数据的前后截图，注意小屏、深色模式和大字号。

## 按改动范围验证

| 修改 | 需要关注 |
| --- | --- |
| 题库、导入与工具 | 运行 `python -m unittest discover -s tools/tests -v`；覆盖五种题型与有图 ZIP，核对同 ID 更新后记录仍能对应 |
| SwiftUI / Shared | `xcodegen generate` 后编译 Shuati 与 ShuatiLite，注意 iOS 14 兼容性；涉及组件时检查两套 Widget |
| Android | 在 `android/` 中运行 `gradle testDebugUnitTest assembleDebug`，正式签名与 API Key 都不需要 |
| AI / 富文本 | 检查未配置、缓存命中、生成失败、追问和长选项；`web/` 在两端共用 |
| 备份与统计 | 同步检查两端的模型、日期精度及兼容读写。涉及格式时更新 Android 备份测试并说明旧版本恢复策略 |

备份样例来自 [BackupTest.kt](android/app/src/test/java/com/shuati/app/BackupTest.kt)。完整互通验证在维护者检查代码后手动运行 Verify，不要让外部 PR 获得发布权限或签名密钥。

## 社区与许可

围绕具体行为和代码讨论，尊重不同经验的参与者。禁止骚扰、歧视和公开他人隐私；维护者可以隐藏私密内容并限制持续干扰讨论的账号。

提交贡献表示你有权提交这些内容，并同意自有贡献按本项目的 [GPL-3.0-only](LICENSE) 条款发布。引入第三方代码或素材时，请说明来源、版本和许可，同步更新[第三方声明](THIRD_PARTY_NOTICES.md)。
