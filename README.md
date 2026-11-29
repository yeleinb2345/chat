# 频岸 · 原生客户端与云打包

Windows 使用 WinForms，Android 使用系统 Activity 和 Java 控件，iOS 使用 Objective-C 和 UIKit。三端直接读取同一套 JSON 接口；没有 WebView、Electron、外部账号登录页或把网页打进壳里的步骤。工程不包含 PHP 服务端、第三方账号或签名密钥。

## 第一次打开

1. 在自己的服务器部署配套的 **频岸 Studio PHP 后端（数据库版本 5）**。域名根目录指向项目的 public 文件夹，并启用有效 HTTPS；浏览器打开 `https://你的域名/native.php?op=capabilities` 应看到 `ok: true` 与 `api_version: 1`。只部署旧 PHP 版会返回 404。不要把约 200 MB 的 PHP 安装器，或整份源码，公开成网站目录。
2. 打开 EXE 或装好 APK；iPhone 的 **unsigned.ipa 不可直接安装**。在「站点 / 设置」填你自己的 HTTPS 根地址并连接，然后用**该站点**的账号登录。Windows 已有设置会优先于出厂预设。不要将 localhost 当成手机访问电脑的地址。
3. 原生端支持读动态、搜索、跟帖与账户互动，会员状态与自己的订单可只读查看。原生版本不声称与网站所有功能一致。注册、找回密码、收款、蓝 V 审核、SMTP 参数和站务在 PHP 网站完成；不将商户私钥或站务权限复制到手机。网页「账户设置 → 已登录的客户端」可远程退出单台设备。

## 在 EXE 内触发云构建

1. **仓库准备一次即可**。自己的 GitHub 仓库须启用 Actions，并在默认分支根目录包含本工程的 native 目录和 .github/workflows/native-build.yml。若用 NativeCloudProject.zip，请先解压，再把**里面的文件**提交；仅上传 ZIP 不会创建工作流。不要上传 PHP 安装器、数据库、签名文件或 .env。
2. 在 GitHub 为**仅这个仓库**建立短期 fine-grained personal access token，授予仓库 **Actions: Read and write**（含读取必要元数据）。只在 Windows 客户端的「云端打包」输入，不发给客服，不输入站点设置，不存进源码或 GitHub Secrets。客户端固定访问 api.github.com，不把此令牌发给你的 PHP 服务器、构建脚本或下载跳转域名。关闭窗口会清掉内存里的令牌。
3. 填写 owner/repo、已提交的分支名，选择 windows / android / ios / all。可以**不预填服务器**，安装后输入；也可选定公开 HTTPS 根地址作为出厂预设。签名默认值是 Android test、iOS unsigned。点击「检查工作流」再提交，核对目标与平台；构建会消耗该私有仓库的 GitHub Actions 配额。
4. 查询运行记录，选中一次构建，查看产物，打开官方 GitHub 下载页。私有仓库下载通常需在浏览器登录对应 GitHub 账号。每个产物 ZIP 里有**完整可执行包**及 SHA‑256 报告，默认保留 7 天。没有下载项先看运行状态。401/403 先检查授权；404 有可能是仓库权限、分支或工作流路径不对。
5. 也可以在网页版 Actions → Signal Shore Native → Run workflow 操作。新仓库的首轮可在同库的特定验收分支 `shore-native/first-build` 开 PR；该事件只运行测试签名、未签名构建，不能调用签名 Secrets。普通 PR 不启动三平台作业。后续由你手动在 EXE 点一次，不会定时或每推送都打包。

## 签名与更新

| 平台 | 默认文件 | 如果用于发布 |
|---|---|---|
| Windows | SignalShore.exe，普通 .NET Framework 4.8 Windows 程序；未加 Authenticode 发布者签名 | Windows 可能提示未知发布者；核对哈希和来源，不要关闭系统安全设置。 |
| Android | SignalShore-Android.apk，已做 Android v2/v3 测试签名，Android 8（API 26）起 | 每次 test 构建产生不同临时证书，不能互相覆盖。要向同一批设备更新，用受保护环境保存固定 keystore 与别名，并在 AndroidManifest.xml 中增加版本号；不要将发布私钥提交 Git。 |
| iOS | SignalShore-unsigned.ipa，为 iPhoneOS arm64 的完整应用包，**不是可双击安装的签名包** | 安装到指定 iPhone 需要自己的 Apple Distribution 证书及含设备 UDID 的 Ad Hoc profile。不是 TestFlight 或 App Store 上架服务。 |

配置正式签名时，请先在 GitHub Settings → Environments 创建下列环境，**仅允许可信默认分支**，按需启用人工审批。签名构建还会由工作流复查默认分支。不要将敏感值填入普通变量或 workflow_dispatch 的输入，也不要对不可信分支开放环境。

- **android-signing**：Secrets 为 ANDROID_KEYSTORE_BASE64、ANDROID_STORE_PASSWORD、可选 ANDROID_KEY_PASSWORD；变量 ANDROID_KEY_ALIAS（默认 shore）。签名模式选 release。
- **ios-signing**：Secrets 为 IOS_CERT_P12_BASE64、IOS_CERT_P12_PASSWORD、IOS_PROFILE_BASE64、IOS_TEAM_ID；变量 IOS_BUNDLE_ID 填 Apple 账户中对应的显式 App ID。签名模式选 adhoc。脚本检查 Team、App ID、证书与已注册设备，签完在 runner 中清理临时钥匙串。只需要未签名 IPA 时不用提供这些信息。

## 本地重建

- Windows：在 Windows .NET Framework 4.8 环境运行 `powershell -File native/windows/build.ps1 -NoPreset -OutputDir dist/windows`。要预填则将 -NoPreset 换成 -ServerUrl 加 HTTPS 地址。可运行 `SignalShore.exe --smoke-ui` 测试真实原生窗口。
- Android：装 JDK 17、Android SDK platform 35 和 build-tools 35.0.0；运行 `python native/android/build.py --out dist/android --sdk "SDK目录" --jdk "JDK目录"`，可选 --site。脚本完成 Java 编译、DEX、资源、对齐、签名、验签。
- iOS：在装有 Xcode 的 Mac 运行 `bash native/ios/build-ios.sh unsigned`；生成 native/ios/build/SignalShore-unsigned.ipa。有上述环境变量时可指定 adhoc。Windows 的交叉编译仅用于未签名产物和静态验证；以官方 Xcode 构建与真机测试为发布依据。

参考：[GitHub 工作流手动启动](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)、[Android 命令行构建](https://developer.android.com/build/building-cmdline)、[Apple 注册设备 Ad Hoc](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/)。
