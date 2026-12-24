# PureMail 比赛仓库分支说明

- `main`：**个人版 PureMail（比赛主线）**，个人版当前工作区快照。
- `dev`：PureMail-Dev 开发验证宿主，完整独立历史。
- `core`：PureMail-Core 共享内核，完整独立历史。

个人版与 Dev 通过 `core.lock` 固定 Core 提交；`core` 分支保留完整 Core 历史，可检出 `core.lock` 对应的提交。
Core 公共能力包括邮件服务、OAuth、模型、组件、自定义背景策略/服务、背景承载组件 `AppBackgroundPage` 与文字调色
`AppBackgroundInk`；Dev 与个人版保留各自页面、HDS 标题栏、路由、Ability 和品牌资源。
