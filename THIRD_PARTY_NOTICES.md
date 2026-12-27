# 第三方组件与素材

本仓库自有代码使用 [GPL-3.0-only](LICENSE)。下列组件沿用各自的许可，不随项目改授 GPL。

- **内置网页资源**：Marked 4.3.0、KaTeX 0.16.22 和 20 个 WOFF2 字体，详见[随应用分发的声明](web/NOTICE.md)。字体的许可不同于 KaTeX 脚本。升级时同时核对脚本、字体元数据、许可证及渲染效果。
- **iOS 研读**：经权利人授权将研读 1.6.0 自有代码适配至本项目，第三方资源保留原许可。[markdown-it、KaTeX、Prism](Reading/YanduWeb/Format-LICENSE.txt)、[Lucide](Reading/YanduWeb/Lucide-LICENSE.txt)、[JSZip](Reading/YanduWeb/JSZip-LICENSE.txt) 及 [KaTeX 内嵌字体](Reading/YanduWeb/OFL.txt) 随阅读页面本地分发。
- **Android**：直接依赖包括 [AndroidX 和 Compose](https://android.googlesource.com/platform/frameworks/support/)、[Kotlin 协程](https://github.com/Kotlin/kotlinx.coroutines)、[Kotlin 序列化](https://github.com/Kotlin/kotlinx.serialization)、[OkHttp](https://github.com/square/okhttp)，主要使用 [Apache-2.0](android/app/src/main/assets/licenses/Apache-2.0.txt)。具体版本见 [Gradle 配置](android/app/build.gradle.kts)。JUnit 和 org.json 用于测试。发布前可在 `android/` 执行 `gradle :app:dependencies --configuration releaseRuntimeClasspath` 核对传递依赖及其声明。
- **Android 备份加密**：[Bouncy Castle Java 1.87](https://github.com/bcgit/bc-java/tree/r1rv87) 的轻量级 API 用于 PBKDF2-HMAC-SHA256，兼容 Android 7。随包提供 [MIT 许可](android/app/src/main/assets/licenses/BouncyCastle.txt)。
- **开发工具**：导入 JSON 和打包 ZIP 不依赖第三方 Python 库。PDF 转换脚本单独使用 [PyMuPDF](https://pymupdf.readthedocs.io/en/latest/about.html)（AGPL 或商业授权）；图标生成脚本使用 [Pillow](https://github.com/python-pillow/Pillow/blob/main/LICENSE)。两者都不打入移动应用。
- **项目资源**：应用图标的绘制脚本位于 [tools/make_icon.py](tools/make_icon.py) 和 [tools/make_android_icon.py](tools/make_android_icon.py)。README 截图来自 iOS 模拟器和自动化测试用题库。系统界面、标志及其他第三方权利归各自权利人。
- **用户内容**：自行导入的题库、图片、模型回复与第三方 API 服务不因使用本软件取得本项目的许可证。贡献题库或图片前，请确认自己有权分发并标明来源。

发布二进制包时，请同时提供对应版本的源码、许可文本和第三方声明。
