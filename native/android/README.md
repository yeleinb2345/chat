# 频岸 Studio · 原生 Android

本客户端使用 Java 编写的 Android Activity 与系统控件，不是 WebView。支持 Android 8.0（API 26）或更高版本。应用标识：`org.signalshore.studio`。APK 只包含客户端，不内置 PHP、SQLite、社区图片或账号。

## 安装与首次使用

1. 将交付目录下的 `SignalShore-Android.apk` 复制到手机并打开安装，或通过自己的调试设备运行 `adb install SignalShore-Android.apk`。只为本次使用的可信文件来源允许安装。
2. 首次启动不预填服务器，也不会自动连接演示站。「连接站点」需填写已部署频岸 Studio 的 HTTPS **根地址**，不能填写网页、子路径或查询参数。客户端先向该站验证原生 v1 接口，无需 GitHub 账号或密钥。
3. 广场可匿名阅读；登录后可浏览关注、发布与回复、点赞、收藏、关注作者、查看通知及本人会员订单。搜索、个人页、会员状态与本人订单使用原生页面。注册及管理会员/支付会明确打开系统浏览器，并且不会转移客户端的登录状态。
4. 换站时，本地令牌按「协议 + 主机 + 端口」隔离，并使用 Android Keystore 密钥加密保存；不会把旧令牌发给新站。站点可撤销令牌。退出会清除该站本地令牌。系统不备份客户端私有数据。
5. 通用交付包仅用于测试。重新独立试签的 APK 与旧包签名不同，Android 不允许直接覆盖：先卸载旧测试版后重装（会清除其本地会话，不影响服务器账号）。正式发布后应使用唯一稳定的自有签名。

真实设备请使用部署者可信的 HTTPS 站点。本机调试可先运行 `adb -s <模拟器序列号> reverse tcp:8800 tcp:8800`，随后在客户端填写 `http://127.0.0.1:8800`。这个地址表示设备自身，不是电脑局域网 IP。明文仅允许 localhost 和 127.0.0.1，不需要开放全局明文或关闭证书校验。

## 从源码构建

依赖 Python 3、JDK 17、Android SDK Platform 35、Build-Tools 35.0.0；设备测试还需要 SDK Platform-Tools。无需 Gradle、Node、WebView 或 GitHub token。以下命令从项目根目录执行。

```sh
sdkmanager 'platforms;android-35' 'build-tools;35.0.0' 'platform-tools'
python3 native/android/build.py --sdk "$ANDROID_HOME" --jdk "$JAVA_HOME" --out dist/android
```

Windows PowerShell 使用 `python -X utf8 native/android/build.py --sdk "$env:ANDROID_HOME" --jdk "$env:JAVA_HOME" --out dist/android`。默认为空站点；显式 `--site ''`（Linux）效果相同，或在明确需要自有部署的发行版传入 `--site https://your-site.example`。可用 `--name` 修改应用展示名。每次构建都重新编译源码、校验 Manifest、签名、四字节对齐和 APK 中的 DEX，生成 APK 与 `verification.json`（APK 和证书 SHA-256）。临时测试签名随机生成，故不同测试构建不具有相同的签名或文件摘要。

### 正式签名 / Linux CI

保留自己的 keystore 离线备份。在受保护的 CI 发布环境中，按同仓库的 Android release 工作流配置 `ANDROID_KEYSTORE_BASE64`、`ANDROID_STORE_PASSWORD`、`ANDROID_KEY_PASSWORD` 三项私密值，以及非机密变量 `ANDROID_KEY_ALIAS`。不要把私钥写入仓库或交付目录，不要在日志中打印密码。使用自有发行密钥时，将密钥材料仅恢复到 runner 临时目录，并通过环境变量 `SHORE_SIGN_STOREPASS`、`SHORE_SIGN_KEYPASS` 传入：

```sh
python3 native/android/build.py --sdk "$ANDROID_HOME" --jdk "$JAVA_HOME" --out dist/android --keystore "$RUNNER_TEMP/release.p12" --alias "$ANDROID_KEY_ALIAS"
"$ANDROID_HOME/build-tools/35.0.0/apksigner" verify --verbose --print-certs dist/android/SignalShore-Android.apk
```

脚本不会搜索或借用电脑上其他私钥。固定相同的包名、签名密钥以及递增的 versionCode 才能通过后续升级覆盖。生产 APK 不应使用自动生成的临时签名。SHA-256 请与对应构建生成的验证文件交叉核对。

## 接口与测试

默认只接受 HTTPS。JSON 传输拒绝重定向；附图只可由同源、已知媒体端点按 ID 加载。登录、帖子/回复、关注、收藏等均调用真实 PHP v1 接口，不使用客户端自称的会员状态或固定交互计数。

```sh
python3 native/android/tests/check_transport.py --jdk "$JAVA_HOME"
python3 native/android/tests/device_smoke.py --adb "$ANDROID_HOME/platform-tools/adb" --serial emulator-5554 --apk dist/android/SignalShore-Android.apk --out dist/android/qa
```

前者以应用实际 Java 传输类访问独立的临时 PHP/SQLite 站点；后者只接受明确指定、没有已安装本包的模拟器，对实际安装的空站点 APK 操作原生控件。两者都需要提供带 PDO SQLite、OpenSSL 的 PHP CLI。测试不连接真站、不使用实际邮箱或支付、不清除整个设备。APK 自身不含测试代码、测试凭据或签名材料。UI 测试将生成截图和机器可读检查记录；这些图片是测试现场记录，不内嵌于成品。
