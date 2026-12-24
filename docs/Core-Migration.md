# 个人版 Core 迁移记录

## 实施前盘点

基线 cc40b16，2.1.0.3 (2010004)，API 26.0.0。原工作区仅有三份未跟踪 PRD。本地 .cache 中 personal-base.bundle、personal-untracked.zip 和 before.hap 分别保存历史、未跟踪文档和已有构建。恢复时在独立目录 clone bundle 的 HEAD，再解压文档，保留原机签名配置。

远端 Dev 1c7a6ce 锁 54822175ade40da8dc4e7118d85485489bd2bb12。本机 Dev 37e14a5 领先一个提交，锁定远端 Core HEAD 及标签 harmony-2.1.0 (292a1979c82314fffc1ef2e37d7d3f58889afa62)。采用后者。Dev 使用 API 26.0.1，个人版保留原目标。依据 Core README 及 docs/harmony 的 FEATURE_MATRIX、INTEGRATION、CHANGELOG、COMPATIBILITY 核对如下。

|已有功能|公开接口|风险与宿主边界|
|---|---|---|
|个人 Microsoft 登录、刷新|OAuthManager、OAuthClient、AccountStore、HuksCrypto|保留个人 provider、身份解析、原回调和注册，核对旧 token|
|收件、后台轮询、文件夹、通知|MailSync、GraphMailService、NotificationService|去重前台触发，核对 Want 和旧缓存|
|写信、回复转发、草稿、附件|OutgoingMail、GraphMailService、AccountStore、AttachmentFiles、编辑器|沿用旧单槽草稿，保留选择器和写信页面|
|详情、已读、星标、归档、删除、移动|MailActions、MailEvents、MockData|写操作等待同步和网络，界面需独立表示待确认状态，不能提前改共享对象|
|搜索、筛选、摘要|MailAi、MailClassifier、LocalMailAi|公共搜索组件改变筛选和材质，保留个人版视图|
|设置、布局、导航|SettingsStore、AdaptiveLayout、GlassMaterial、RouteParams|仅使用原有 600 vp 分界，保留个人 HDS 策略，不新增权限及系统入口|

## 2026-12-24 变更日志

- 按 Dev 的 Node 24、.core、features.json、installCore、applyHarmonyManifest、生成清单和 core.lock 流程组装。个人版以锁文件作为输入，校验完整 SHA、来源、工作区、已有生成物哈希和权限。首次克隆需要仓库读取权限。重复组装更新 0 文件。构建入口见 README。
- 移除个人版自维护的 common/mail 全套服务、OAuthClient、OAuthManager、OAuthModels、OAuthPkce、OAuthUrl、AccountStore、HuksCrypto、SettingsStore、NotificationService、MailEvents、MailAi、MailModels、编辑器资源及重复公共辅助文件。由官方安装器生成到忽略的 ets/core 和 rawfile/core 下，未改写 Core 文件。个人版保留 OAuthProviders、原注册及从旧客户端拆出的 OAuthIdentity，保留设备文件选择、路由、写信表单和本地已发占位显示。详情附件交给 AttachmentFiles，附件名通过 AccountStore 缓存并可检索。
- 详情打开时通过 ReadPresentation 临时更新列表、仅看未读、标题、侧栏及账户计数。同封邮件等待期间不重复提交，Core 负责 PATCH、缓存和事件。请求失败恢复计数，服务器成功但本地保存失败单独提示。未确认时进程被杀不保证送达，见 [上游需求](Core-Requests.md)。
- 合并前台和启动刷新，移除 onPageShow、详情退出、操作回调和同步完成时的多余刷新。按活动账户显示 syncStatus，目录内容相同时沿用已有数组。首帧等待偏好加载，取消窗口强制切回系统配色。通知取出一次，核对账户和收件箱，保留写信中的内容。
- 保留个人版所有页面与组件、HDS GlassMaterial、主题资源、导航、原图标和原 600 vp 布局阈值。只启用 adaptiveLayout 可选项，其他新增能力关闭。Core 公共邮件服务默认安装。官方安装器在开启任一原生能力时包含共享 Harmony 模块，个人版未注册卡片、隐私窗口、日历、工作台或其他新增入口。打包后的 module.json 仅有 INTERNET，扩展仍为 MailSyncSchedulerExtension 和 EntryBackupAbility。
- AppScope、module.json5、原路由、基础和深色资源与 Git 基线一致。个人版 OAuthSecrets 与旧文件 Git 对象相同。包名 com.yuki.puremail、版本 2.1.0.3 / 2010004、回调 http://localhost:53682/、原签名和版本策略未变。新旧包验签均通过，证书链 SHA-256 一致。

## 构建与回归

本地签名测试包位于 build/verification/PureMail-2.1.0.3-Core-292a197-signed.hap，SHA-256 为 A91870C2DF28089CBD90EF601C9FAA4234CDD5E37974E60537A238CCAABA0F9E。使用本机 DevEco 调试构建、SDK verify-app 及 hdc install -r。不是市场发布包。完整编译记录 307 条 ArkTS 警告（Core 路径 263，宿主 44，主要是潜在异常、旧 API 和设备能力提示）。build/verification 下保留 build.log、tests.log。Core 47 项和个人版 12 项共 59 项全部通过。Node 测试以内存替代网络、设备和存储，不代表真实收发。

|项目|结果与限制|
|---|---|
|原 2.1.0.3 同版本覆盖|手机模拟器通过。未卸载、未清数据。安装时间和 UID 不变，1 个活动账户、1 条令牌记录、6 封缓存、1 份文件夹缓存保持。设置文件 SHA-256 在覆盖前后完全一致。旧版空草稿槽中创建测试草稿，覆盖后核对主题和编辑器，随后仅删除该测试草稿。新 last_sync 字段写入并在多次同步后推进。|
|视觉对照|首次覆盖前后同一分钟的深色收件箱截图 SHA-256 均为 95BFBDB15C76B0BA68377FAC276545D34E9F21FD3A41D68C026AB3056E5F2D48。最终包浅色和深色冷启动均检查，最后恢复原深色。切换主题会重写设置文件。截图含私有信息，仅留在本机 .cache，未放入交付包。截图一致不证明没有瞬间闪烁。|
|已读与同步|模拟器使用已有 Microsoft 账户。原 6 封均已读，手动标未读并刷新，缓存变 5 封已读，顶部 1 封未读且行显示蓝点。打开后快速返回，蓝点和计数消失。下拉、前后台、强停重启及完成同步后仍为 6 封已读。最终包重复验证。未用第二客户端独立查询。|
|星标、列表、搜索|真实账户取消星标并刷新，3 变 2，恢复后重启同步为 3。连续 5 次详情进退、滑动、下拉和搜索命中 3 封。短列表不足以验证大邮箱滚动性能。|
|通知|本机测试通知已在系统通知中心显示，点击回到收件箱。单封目标解析和一次消费由自动化覆盖。实际新邮件后台送达、冷启动定位详情待验。|
|写信及其他操作|真实回复和转发只检查写信页预填的收件人、主题和引用正文。发送、带附件请求、归档、移入垃圾箱、永久删除在模拟传输测试中验证，未对外发信或删除原邮件。|
|登录、多账户、网络|旧登录可用。新登录回调、状态校验、过期刷新、跨账户隔离、慢请求、拒绝、断网回滚重试和缓存失败有自动化覆盖。没有第二个实际登录账户，未强制令牌过期或修改设备网络。|

## 发布门槛

**暂不发布。** 真机验收需覆盖以下各项并由负责人确认。

1. 在手机和平板用现有签名覆盖升级，核对多账户、草稿附件、主题签名和设置。完整新登录、自然过期刷新、重授权、切换账户并测试弱网和断网恢复。
2. 使用指定的测试收件人和可丢弃邮件测试新收件、发信、回复、转发、附件下载、归档、移动、删除、文件夹及第二客户端状态。触发真实新信通知，检查冷启动、热启动和写信时点击。
3. 大邮箱连续快速滚动、打开返回、同步中切换账户、下拉刷新、前后台和重启。录屏逐帧检查深浅色、平板布局、标题闪烁、空白帧和滚动位置，采样帧耗时与重复请求。检查慢速写入中断情况。

## 只读复核

个人版独立 .core 与 Dev 的 .core 均为 292a1979c82314fffc1ef2e37d7d3f58889afa62，工作区干净。Dev 本地 HEAD 37e14a5201d7fdd69756bfeff2d35ddd1247f6c2，仍领先远端一提交且无工作区变动。前后两次 git ls-remote 核对 Dev HEAD 1c7a6cea7032530ae6d85ea01437146c916fdf8f、Core HEAD 和标签指向未变。未向任何仓库推送，未改 Core 及 Dev，未提交市场。个人版改动未暂存，原三份未跟踪文档保留。
