# 从源码构建

应用不需要自建后端。首次构建需要下载开发工具和依赖；离线练习、调试版构建与示例测试不需要 API Key 或维护者的签名文件。

```sh
git clone https://github.com/LYX3651/shuati-app.git
cd shuati-app
```

## Android

使用 JDK 17、Android SDK Platform 35、Android Build Tools 和 Gradle 8.11.1。仓库没有 Gradle Wrapper，请安装指定版本的 Gradle 并将其加入 PATH，或在 Android Studio 中打开 `android/`。Android SDK 位置可通过 `ANDROID_HOME` 或本机 `android/local.properties` 设置。

在仓库根目录执行：

```sh
cd android
gradle --version
gradle testDebugUnitTest assembleDebug
```

调试包位于 `android/app/build/outputs/apk/debug/app-debug.apk`（相对仓库根目录）。调试包和发布包签名不同，请用模拟器或单独的测试设备。需要迁移时先导出并妥善保管备份。

**构建自己的发布包**：在 `android/` 运行 `gradle testReleaseUnitTest assembleRelease`。不配置密钥则生成未签名的 release，不会使用调试签名冒充正式包。以下环境变量只供发布者使用：

| 名称 | 作用 |
| --- | --- |
| `KEYSTORE_FILE` | 本机 PKCS#12 签名文件的绝对路径 |
| `KEYSTORE_PASSWORD` | 签名库和密钥密码，使用私有环境或 CI Secrets 提供 |
| `KEY_ALIAS` | 别名，默认 `shuati` |
| `VERSION_CODE` | 整数版本号，本地默认 1。覆盖升级要使用同一签名并递增版本号 |

签名成功后输出 `app/build/outputs/apk/release/app-release.apk`。公开发布自己的派生应用时请更换应用 ID 和签名，避免与原版冲突。

## iOS

仓库的构建流程使用 macOS、Xcode 26 和 XcodeGen。先在 Xcode 安装 iOS 平台与模拟器，切换到正确的 Xcode。以下命令在仓库根目录执行：

```sh
brew install xcodegen
xcodegen generate
xcodebuild -list -project Shuati.xcodeproj
```

打开 `Shuati.xcodeproj`，选择 **Shuati**（iOS 26+）或 **ShuatiLite**（iOS 14+）。两者各自包含 Widget 和导入研读（ReadingShare）扩展。研读网页以 YanduWeb 文件夹打包，保留文件名和相对路径。工程文件由 [project.yml](../project.yml) 生成；修改工程配置请编辑 YAML，重新生成后再编译。

只验证两个目标是否能编译，可执行：

```sh
for scheme in Shuati ShuatiLite; do
  xcodebuild -project Shuati.xcodeproj -scheme "$scheme" -configuration Debug \
    -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath build CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY="-" build || exit 1
done
```

模拟器程序不是手机安装包。真机测试需要为主程序、Widget 和 ReadingShare 分别配置匹配的团队、签名和 Bundle ID，覆盖工程默认的禁用签名设置。要生成未签名 IPA，请参照 [Build IPA](../.github/workflows/build-ipa.yml) 的设备构建与打包步骤，使用 `iphoneos`。签名时保留扩展，安装后先启动一次主程序。PDF 共享收件箱可选：为主程序和对应的 ReadingShare 启用同一个 App Group，并将其标识写入两者的 ReadingAppGroup Info.plist 字段。默认不配置，分享时用户可选择本机临时传递或直接用刷题打开 PDF。

UI 测试使用 Debug 模式的 `SHUATI_DEMO` 入口。单题讲解测试可在有内置示例题库的全新模拟器运行；完整恢复测试还需要安装两套应用并把测试备份放入模拟器的文件提供器，具体准备步骤见 [Verify](../.github/workflows/verify.yml)。

## 题库工具

需要 Python 3.10 或更高版本。以下命令在仓库根目录执行；若系统使用 `python3`，请相应替换。

```sh
python -m unittest discover -s tools/tests -v
python tools/pack_bank.py examples/bank.json moon.zip
```

PDF 转换是独立的可选功能。建议在虚拟环境中安装 [PyMuPDF](../THIRD_PARTY_NOTICES.md)，仅处理有权使用的文档：

```sh
python -m pip install pymupdf
python tools/pdf2bank.py input.pdf --title my-bank
```

支持常见排版的单选、多选和判断题，默认输出在原 PDF 同目录的 `banks_out/my-bank/`。脚本读取文本层，不做 OCR。请人工核对题号、选项、答案和未识别项。图标源文件已随仓库提供，常规构建无需安装 Pillow 或重新绘制图标。

## 自动化与发布

| 工作流 | 触发方式及范围 |
| --- | --- |
| [Contributor checks](../.github/workflows/checks.yml) | PR 与手动运行检查工具示例和 Android 调试版；推送到 main 时检查示例。不读取发布凭据 |
| [Verify](../.github/workflows/verify.yml) | 手动或推送到 `verify/**`。从 Android 生成虚构备份，在两套 iOS 应用中恢复、截图并回传 Android 验证 |
| [Build APK](../.github/workflows/build-apk.yml) / [Build IPA](../.github/workflows/build-ipa.yml) | 上游 main 的对应平台、共享资源或工作流发生变化时发布；也可在 main 手动触发。Fork 不会因普通推送自动发布 |

Android 发布工作流读取 `KEYSTORE_B64`（PKCS#12 文件的 Base64）与 `KEYSTORE_PASSWORD` 两个仓库 Secrets，使用默认别名。先运行单元测试，再加载签名文件并校验 APK；缺少凭据时不会发布。iOS 必须编译两个设备目标并检查可执行文件和扩展才会打包。

构建任务默认只有源码读取权限；独立发布任务读取产物并创建 Release。每次发布以平台、运行号和重试号组成独立标签，例如 `ios-build-12-1`，绑定实际构建提交。首次开源前的 `latest` 和 `android-latest` 保留为历史版本，不再删除并重建。
