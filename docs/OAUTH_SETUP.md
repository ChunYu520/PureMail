# Microsoft 邮箱登录配置

PureMail 只提供 Microsoft 邮箱登录，使用 Microsoft OAuth 2.0 授权码 + PKCE 与 Microsoft Graph。支持 Outlook.com，以及托管在 Microsoft 365 / Exchange Online 的工作或学校邮箱；自定义域名邮箱直接输入完整地址即可。

自定义域名本身不代表邮箱由 Microsoft 托管。若邮箱不在 Microsoft 365 / Exchange Online，或组织策略禁止第三方应用/用户同意，Microsoft 登录或 Graph 邮件访问会失败。

## Microsoft Entra 配置

1. 在 [Microsoft Entra 管理中心](https://entra.microsoft.com/) → **App registrations** 创建 public client 应用。
2. Supported account types 选择 **Accounts in any organizational directory and personal Microsoft accounts**，以允许工作/学校账号和个人 Outlook.com 账号。
3. 在 **Authentication** → **Mobile and desktop applications** 添加回调地址：

   ```text
   http://localhost:53682/
   ```

4. 在 **API permissions** → **Microsoft Graph** → **Delegated permissions** 添加：`openid`、`profile`、`email`、`offline_access`、`User.Read`、`Mail.ReadWrite`、`Mail.Send`。需要时请管理员授予同意。
5. 将 **Application (client) ID** 写入 `host/oauth/OAuthSecrets.ets` 的 `MICROSOFT_CLIENT_ID`，然后执行 `node tools/assemble.mjs` 并重新构建应用。它是公开的应用标识，不是 client secret；应用使用 PKCE，不需要 client secret。

## 自定义域名登录

在添加账户页输入完整地址，例如 `alex@contoso.com`。应用把该地址作为 `login_hint` 传给 Microsoft 的 `common` 登录端点，因此个人租户域名和 Microsoft 365 自定义域名都能使用同一条登录流程。Microsoft 授权成功后，应用从 ID token 获取邮箱地址，并用 Graph 验证账户与读取收件箱。

如果租户要求管理员同意、条件访问或已禁用用户同意，需要由该 Microsoft 365 租户管理员配置。PureMail 不会绕过组织策略。

## 相关代码

- `host/oauth/OAuthProviders.ets`：Microsoft Entra 端点、回调和 Graph scopes。
- `entry/src/main/ets/core/common/oauth/OAuthClient.ets`：授权码与令牌交换。个人邮箱身份解析在 `host/oauth/OAuthIdentity.ets`。
- `entry/src/main/ets/core/common/oauth/OAuthManager.ets`：登录、加密令牌存储与刷新。
- `entry/src/main/ets/core/common/mail/GraphMailService.ets`：Graph 收件、发信及邮件状态操作。
- `entry/src/main/ets/pages/AddAccount.ets`：Microsoft 专用账户向导。

邮件账号与令牌数据仍保存在设备本机；OAuth 令牌经 HUKS 加密后写入 RDB。
