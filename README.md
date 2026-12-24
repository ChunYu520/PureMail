<p align="center">
  <img src="AppScope/resources/base/media/puremail_icon.png" width="108" alt="PureMail 冰蓝色应用图标">
</p>

<h1 align="center">PureMail</h1>
<p align="center">为 HarmonyOS 打造的 Outlook 与 Microsoft 365 邮件客户端</p>
<p align="center"><strong>2.1.0 SP5</strong> · ArkTS · ArkUI · HDS · Microsoft Graph</p>

PureMail 可以在同一台设备上管理个人邮箱和工作邮箱。你可以在收件箱切换账号、搜索邮件、查看待办，也可以为不同账号单独设置新邮件提醒。

## 支持哪些邮箱？

| 邮箱类型 | 登录条件 |
| --- | --- |
| Outlook.com、Hotmail 等个人邮箱 | 使用 Microsoft 个人账号登录 |
| Microsoft 365 工作或学校邮箱 | 邮箱由 Exchange Online 托管，组织允许应用访问邮件 |
| 企业自定义域名 | 使用完整邮箱地址登录，需满足上述 Microsoft 365 条件 |

目前仅支持 Microsoft 邮箱，暂不提供通用 IMAP 或 SMTP 配置。

## 主要功能

- **收件箱**　切换重点和其他邮件，按主题、发件人或正文搜索，下拉刷新时增量获取新邮件。
- **阅读与撰写**　缩放 HTML 邮件、打开网页链接，撰写、回复、转发邮件并管理签名。
- **邮件重点**　在设备上通过本地规则提取摘要和待办，可在设置中关闭。
- **同步与提醒**　设置同步间隔、免打扰时段和分账号提醒。点击新邮件通知可返回 PureMail。
- **外观**　支持浅色、深色与自定义强调色。在支持的设备上，按钮和标题栏使用系统沉浸光感材质。

> 后台同步由 HarmonyOS 调度。设置的间隔是期望频率，实际执行时间会受系统调度、网络和电量影响，无法保证实时送达。收不到提醒时，请先检查系统通知权限，再检查应用内的新邮件通知、分账号提醒和免打扰设置。

## 2.1.0 SP5 更新

- 写信时可在正文中插入图片和链接，回复或转发时可保留原邮件的富文本格式。
- 在支持的设备上，可用独立窗口阅读或写信，也可从其他设备拍摄并预览附件。
- 新增邮件概览、重要邮件和快捷写信三种桌面卡片，可按账户筛选并隐藏邮件详情。
- 首页菜单新增设置入口。开发者设置可切换 Microsoft 登录使用的 Client ID。

查看 [完整更新日志](CHANGELOG.md)。

## 2.1.0 SP4 更新

- 个人版迁移到 PureMail Core 共享内核，经官方 `installCore` 组装，`core.lock` 固定内核提交。
- 搜索栏改为透明悬浮层，输入框使用毛玻璃材质，邮件从搜索框下方滚过。
- 保留个人版页面、主题、图标和原有交互，签名与包名不变。

## 本地开发

使用安装了 **HarmonyOS SDK 26.0.0** 的 DevEco Studio。项目的目标版本和最低兼容版本见 [构建配置示例](build-profile.example.json5)。

### 1. 获取代码

在 PowerShell 中执行以下命令。已有本地签名配置时会保留原文件。

```powershell
git clone https://github.com/yuki-hmos/PureMail.git
Set-Location PureMail
if (-not (Test-Path ./build-profile.json5)) {
    Copy-Item ./build-profile.example.json5 ./build-profile.json5
}
```

### 2. 配置 Microsoft 登录

按 [Microsoft OAuth 配置指南](docs/OAUTH_SETUP.md) 注册公共客户端、设置回调地址和 Microsoft Graph 委托权限，并填写应用的客户端 ID。登录使用 OAuth 2.0 授权码流程和 PKCE，无需在客户端保存应用密钥。

### 3. 组装 Core、测试和构建

使用 Node.js 24，首次组装需有 PureMail-Core 的读取权限。个人版采用 [core.lock](core.lock) 的完整提交及 [features.json](features.json)。运行前请核对 [迁移与验收记录](docs/Core-Migration.md)。

```powershell
node tools/assemble.mjs
node --test .core/tests/*.mjs tests/*.mjs
node tools/build.mjs --install
```

组装器在首次运行时检出固定提交，校验来源、版本和工作区，通过官方 installCore 生成依赖。后续不自动跟随 main。不要编辑 .core、entry/src/main/ets/core 或生成资源。宿主适配在 host 下，修改后重新组装。已有依赖时可省略 --install。构建使用本机 DevEco 和个人版签名，可用 DEVECO_HOME 指定安装目录。

### 4. 使用 DevEco Studio

1. 用 DevEco Studio 打开项目根目录，等待依赖同步完成。
2. 在 **Project Structure → Signing Configs** 配置本机签名，确认 `default` 产品的 `signingConfig` 与签名配置名称一致。
3. 真机调试时选择 `entry` 模块运行。发布时切换到 `release` 构建模式，使用发布签名执行 `assembleApp`。

| 构建产物 | 默认输出目录 |
| --- | --- |
| 应用市场 APP | `build/outputs/default/` |
| 设备安装 HAP | `entry/build/default/outputs/default/` |

如果只有 `unsigned` 文件，请检查产品引用的签名配置是否存在，以及证书、密钥库和 Profile 路径是否有效。请勿提交本机的 `build-profile.json5`、签名文件或密码。

## 项目导航

| 目录 | 内容 |
| --- | --- |
| [pages](entry/src/main/ets/pages) | 收件箱、阅读、写邮件和设置页面 |
| [components](entry/src/main/ets/components) | 邮件列表、账号切换和设置组件 |
| [Core 邮件服务](https://github.com/ChunYu520/PureMail-Core/tree/292a1979c82314fffc1ef2e37d7d3f58889afa62/src/main/ets/common/mail) | Microsoft Graph 接口、同步、邮件操作和 HTML 处理 |
| [个人版登录适配](host/oauth) | Microsoft 登录与授权 |
| [entryability](entry/src/main/ets/entryability) | 应用入口和后台同步任务 |

[隐私政策](docs/PRIVACY_POLICY.md) · [用户协议](docs/TERMS_OF_USE.md) · [反馈问题](https://github.com/yuki-hmos/PureMail/issues)

反馈时请附上应用版本、系统版本和复现步骤。截图请遮盖邮箱地址、邮件正文和验证码。
