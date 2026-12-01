# PureMail implementation status

Updated: 2026-11-01

## Product scope

- Account sign-in is Microsoft only: Outlook.com and Microsoft 365 / Exchange Online, including custom domains. All accounts use Microsoft OAuth and Graph; the UI no longer offers password, IMAP, SMTP, Gmail, or domestic-provider login.
- Previously saved non-Microsoft account rows are hidden and not synchronized. They remain in the local database; they are not deleted automatically.

## Working in the current code

- Native HarmonyOS app shell, navigation, settings, and responsive mail list.
- HDS `HdsSideBar` / `HdsSideMenu` now provide the mailbox's responsive sidebar and nested folder/account/settings menus. Settings rows use HDS `HdsListItem` with API 26 state styles.
- The mailbox overlay closes on a tap in the content area; the navigation overflow uses HDS's native menu popup. Its title bar uses `GRADUAL_BLUR` over the first 56vp of scroll.
- Each destination page has an explicit HDS back action that pops one route from the shared navigation stack.
- Theme settings use HDS `HdsColorPicker`; the chosen accent color is saved in Preferences and applied through AppStorage across the app.
- The inbox opens at startup. Switching accounts changes the active account and filters the mailbox list to that account; sender avatars use a stable multi-color palette.
- Microsoft Entra OAuth/PKCE sign-in and Microsoft Graph inbox fetch, message actions, and text sending.
- Account credentials and OAuth tokens are stored encrypted with HUKS; account records and preferences use RDB/Preferences.
- Inbox messages are cached in RDB and loaded at startup. Read/star changes, archive/trash state, sent copies, and account deletion are written to the local cache.
- A single active account is maintained in persistent storage. Removing the last account returns the app to its empty state.
- Startup stays on a login gate until a Microsoft OAuth account exists; the inbox and its actions remain hidden before sign-in. Existing Outlook password records can be upgraded by signing in to the same address.
- New unread messages discovered during a later sync can publish a Notification Kit notification. The global/per-account switches and do-not-disturb window are applied.
- The selected sync interval now drives polling while the app is foregrounded; returning to the app also triggers an immediate sync.

## Still incomplete for a dependable release

1. **Sync engine:** Graph fetches a bounded inbox snapshot; delta cursors, folder discovery/mapping, server delete reconciliation, and background sync are not implemented. The interval setting only controls foreground polling.
2. **Message actions:** read/star/archive/trash operations are mirrored to Microsoft Graph. Retry queues and undo are absent.
3. **Notifications:** Notification Kit runs only when a foreground/manual sync finds new mail; there is no background sync trigger yet, so this is not a dependable new-mail alert system.
4. **Compose:** text send works; attachment selection, durable drafts, HTML composition, and server-backed sent-folder reconciliation remain unfinished.
5. **Validation:** tests are still scaffolding. Real-device checks are needed for Outlook.com and Microsoft 365 custom-domain accounts, tenant consent policies, weak networks, and process restart.

## Recommended next milestones

1. Add integration coverage for RDB migrations, cache reload, account removal, and sync replacement.
2. Add Graph delta synchronization and folder mapping; keep the current snapshot path as recovery after cursor reset.
3. Add an idempotent operation queue for offline read/star/move/delete/send.
4. Wire user-approved notifications and WorkScheduler with the saved interval and do-not-disturb window.
5. Finish drafts and attachment sending, then validate provider behavior on devices.

The detailed feature requirements remain in [PRD.md](./PRD.md). Its original audit table records the review-time state and should not be treated as a current implementation inventory; this file is the current code snapshot.
