# 频岸 iPhone 客户端

这是用 Objective-C 和 UIKit 编写的原生应用，目标 **iPhone / iOS 15.0 及以上**。没有 WebView，也不把 GitHub 凭据当作站点登录凭据。

**重要：** 随附的 `SignalShore-unsigned.ipa` 含真正的 arm64 iPhoneOS 可执行程序，不是模拟器构建，但没有 Apple 签名或设备描述文件，**不能直接安装到普通 iPhone**。本次在 Windows 上完成了交叉编译与包结构检查；未在 Xcode、iPhone 或模拟器上运行。不要仅将 unsigned 文件改名为 signed。

### 使用体验

- 初始窗口有「动态」「发现」「通知」「我的」四个原生标签。首次未配置站点时显示「连接你的社区」；点开后输入支持频岸移动 API 的 HTTPS 根地址，选择「验证并连接」。编译时的预填地址也需要本人确认。
- 游客可看公开动态、发现、个人页和帖子详情。本站账号登录后可以发文字动态、回复、喜欢、转发、收藏、关注、屏蔽和举报，阅读通知。在「我的」可查看会员、蓝 V 及自己的近期订单。会员入口只读，不在 iOS 中收款。新账号注册、邮箱验证和密码找回在对应站点网页办理，不要把站点密码给其他服务器。
- 连接 `/native.php?op=capabilities` 探测 API v1；令牌以站点为作用域，保存在仅此设备、解锁时可读的 Keychain。客户端只收同源的站内图片，不跟随网络重定向。切换站点会清除旧站点本地会话；退出时请求服务器撤销令牌。若撤销时断网，可在原站点的会话管理中复核。

### 在 Mac 或仓库 Actions 构建

使用有官方 iPhoneOS SDK 的 Xcode 16+。完整项目根目录下运行：

```sh
bash native/ios/build-ios.sh unsigned    # 不用证书；不是普通 iPhone 安装包
bash native/ios/build-ios.sh adhoc       # 仅在已经安全注入签名材料后执行
```

默认 bundle ID 为 `org.signalshore.client`，可用非机密变量 `IOS_BUNDLE_ID` 覆盖；`IOS_DEFAULT_SITE` 是可选 HTTPS 根网址，只作预填。仓库的原生构建工作流可手动选择 `platform=ios`、`ios_sign=unsigned|adhoc`；`server_url` 映射到预填网址。若仅解压 iOS 源码包，请在解压出的 `native/ios/` 下运行 `bash build-ios.sh unsigned` 或 `adhoc`。输出在同目录的 `build/`。

Ad Hoc 仅支持匹配的 Apple Distribution 证书及含已注册设备列表的授权文件，不是 App Store 发版。将 `IOS_CERT_P12_BASE64`（含私钥的 P12）、`IOS_CERT_P12_PASSWORD`、`IOS_PROFILE_BASE64`、`IOS_TEAM_ID` 放在受限的 `ios-signing` 环境中。不要在聊天、代码、输出文件或日志中粘贴这些材料。运行器使用临时钥匙串，验证证书与 profile、导出签名、团队和 entitlement。实际安装还需目标 iPhone 被允许且签名有效。参见 [Apple：创建 Ad Hoc 描述文件](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/)。

### Windows 构建的范围与复核

`Sources/Shore.m` 为两条路径共用的业务代码。Xcode 直接导入官方 UIKit/Security 头文件；Windows 路径使用自己声明的最小公开接口和本地生成的链接声明，不分发 Apple SDK。Windows 有官方 Zig 0.14.1 与支持 Darwin 的 LLVM lld 后，可在本目录执行：

```text
python build-cross.py --zig PATH_TO_ZIG --ld64 PATH_TO_LLD --out build/SignalShore-unsigned.ipa
python check_project.py
python verify_ipa.py build/SignalShore-unsigned.ipa --require-symbol-evidence
python test_verify_ipa.py build/SignalShore-unsigned.ipa
```

`check_project.py` 检查工程、共享 scheme、图标、Scene 和四标签首屏的绑定；`verify_ipa.py` 核对 Mach-O 设备平台、入口、系统框架、ZIP 可执行权限、图标资源与签名状态。未剥离的交叉构建可额外强查符号；Xcode Release 的符号可能被剥离或压缩，不把符号名当作运行凭据。交付包旁有 SHA-256 与检查结果；这些都不能替代在受支持 iPhone 上安装、启动和交互测试。
