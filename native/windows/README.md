# 频岸 Windows 桌面版

这是用 C# / Windows Forms 编写的本机程序，不含 WebView、Electron、浏览器或 PHP。浏览社区、发布/回复、查看通知、账户状态和查询云端构建均由原生控件完成。只有在你点击 GitHub 构建页或下载入口时才打开系统浏览器。

## 使用

1. 在 Windows 10/11、.NET Framework 4.8 或 4.8.1 上运行 **SignalShore.exe**。它不要求 Python、Node、PHP、管理员权限或安装器。文件未做商用代码签名；请核对发布者提供的 SHA-256，勿为它关闭系统防护。客户端不是服务器或离线数据库。
2. 本次发布为 **不预填**：全新安装且没有已保存站点时，程序首先显示空白设置页，不会向回环地址或其他站点发起请求。打开 **站点与登录** → 输入你信任的频岸 HTTPS 根地址 → **连接此站点**。服务端必须已部署新版 `/native.php`、初始化数据库并返回 API v1。地址不能含子路径、查询或用户名密码；明文 HTTP 仅限本机回环。登录表单会显示实际提交的站点。
3. **广场**可匿名浏览；双击动态或“打开详情”可进入讨论，单击选中后显示正文和附图。点击缩略图或“查看附图”原生放大，Esc 关闭。搜索支持动态和用户；“作者资料”进入个人资料。登录后可发帖、回复、关注、喜欢、收藏，查看关注流、书签、通知和 **我的账户** 中的邮箱验证、会员状态；**本人订单**可只读查看订单编号、人民币金额、状态、渠道与时间。蓝勾为本站身份认证，不是第三方平台认证。购买会员和申请认证请在你部署的站点完成。
4. 应用只在 `%LOCALAPPDATA%\SignalShore\server.txt` 记住所连接的地址；邮箱密码、站点会话令牌、GitHub 令牌均不写盘、不写日志。退出本站会尝试撤销服务器会话；关程序或切换站点仅忘记本机令牌，不等于服务器撤销。不要在不信任的电脑上输入令牌。

## 云端打包

- 在自己的 GitHub 仓库默认分支根目录提交 `NativeCloudProject.zip` 解压后的文件，包括 `.github/workflows/native-build.yml`，并启用 GitHub Actions。客户端**不会**替你创建仓库或提交代码。
- 打开 **云端打包**，填写 `owner/repository`、分支或标签、平台、iOS 签名模式 unsigned/adhoc、Android 签名模式 test/release、要预置的服务器根地址。模式本身不是密钥。不想把服务器写进构建产物时，请显式勾选 **不预填，安装后自己填**；无需先连接频岸站点，确认弹框会标明此项。勾选时工作流收到空字符串作为 server_url。没有勾选时，空白和无效地址均会被拒绝，不会静默回退。需要预置地址的云端模式只接受公开 HTTPS 地址；提交前检查域名解析，如得到内网或保留地址则拒绝。该检查不保证外网长期可达。普通本地开发连接仍支持回环地址。地址会出现在工作流输入和构建产物中，不能含秘密。
- 在 GitHub 为**这一仓库**创建 fine-grained personal access token，仅给仓库 Actions **Read and write** 权限，并设置短有效期。令牌只需在本机遮罩输入框填写，绝不能发到聊天、上传到仓库或填入工作流。可点“清除令牌”；退出应用也会清除引用。托管内存不承诺防范本机恶意程序或取证。
- “检查工作流”只读；点击 **提交构建…** 后会列出目标仓库、工作流、平台、分支和服务器，确认才向 `https://api.github.com` 的固定 `native-build.yml` 提交。向工作流传入的仅有 `platform`、`server_url`、`ios_sign` 和 `android_sign`，不是令牌。不触发真实构建即可检查本地程序。GitHub 可能按仓库计费，执行前确认分支和维护者可信。
- 点击“查询最近构建”，选中运行，然后“查看产物”。选择未过期的条目后“下载所选产物”。打开的地址只可能是由已校验的仓库名和数值 ID 组成的 `https://github.com/.../actions/runs/...`；客户端不打开服务端给出的任意链接、不附加 PAT。私有库的下载可能需要你在系统浏览器登录 GitHub。GitHub API 不跟随重定向，站点凭据绝不用于云构建；程序不会自动下载、解压或执行构建产物。
- iOS 真机安装仍需要开发者签名和供应配置，Android 正式发布也需要你自己保护的签名凭据；客户端不会索要这些秘密。

## 编译与验证

在 Windows PowerShell 5.1+ 或 PowerShell 7 中运行（未依赖 NuGet）：

```powershell
 .\build.ps1 -NoPreset -OutputDir .\dist
# 或显式预置：
.\build.ps1 -ServerUrl 'https://community.example.org' -OutputDir .\dist
$p = Start-Process .\dist\SignalShore.exe -ArgumentList '--smoke-ui' -PassThru -Wait -WindowStyle Hidden
$p.ExitCode   # 0 表示已创建原生窗口并通过路由及凭据隔离边界检查
.\test.ps1 -ServerUrl 'http://127.0.0.1:8800'
```

`test.ps1` 使用与 EXE 相同的窗口/网络类先用内存响应模拟四个 GitHub 请求及失败场景（不触网、不用真令牌），再进行只读联机验收（需要本地演示数据）。若需验证写入，**只在独立回环测试库**设置测试账户的 `SHORE_QA_EMAIL`、`SHORE_QA_PASSWORD` 后运行 `test.ps1 -ServerUrl <回环地址> -IsolatedWrite`；会实际发布测试动态。此路径不触碰 GitHub。退出码 0 表示通过。独立集成测试工具不编入客户端。无预置发布还可用 --smoke-blank 启动自检：自动创建真实设置页，断言没有站点对象、服务请求次数为 0，并验证不登录站点仍能打开云端页。

协议参考：[GitHub 工作流 API](https://docs.github.com/en/rest/actions/workflows)、[构建运行](https://docs.github.com/en/rest/actions/workflow-runs)、[产物](https://docs.github.com/en/rest/actions/artifacts)。