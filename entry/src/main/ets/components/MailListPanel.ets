import { AccentColors } from '../common/AccentColors';
import { uiMaterial } from '@kit.ArkUI';
import { SafeArea } from '../common/SafeArea';
import { GlassMaterial } from '../common/GlassMaterial';
import { AiInsight, MailAi } from '../common/MailAi';
import { FolderInfo, Folders, MailAccount, MailItem, MockData } from '../model/MailModels';
import { MailCard } from './MailCard';
import { AiInsightCard } from './AiInsightCard';
import { MailActions } from '../common/mail/MailActions';
import { MailSync } from '../common/mail/MailSync';
import { MailClassifier } from '../common/mail/MailClassifier';
import { LocalMailAi } from '../common/mail/LocalMailAi';

@Component
export struct MailListPanel {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_mail_insights_enabled') @Watch('onInsightsChanged') insightsEnabled: boolean = false;
  @Prop @Watch('onFolderChange') currentFolder: string = 'inbox';
  @Prop accountId: string = '';
  @Prop @Watch('onTick') refreshTick: number = 0;
  @Prop @Watch('onSearchTick') searchTick: number = 0;
  @Prop onlyUnread: boolean = false;
  @Prop syncError: string = '';
  @Prop syncing: boolean = false;
  onRetrySync: () => void = (): void => {
  };
  onReauth: () => void = (): void => {
  };
  @Prop @Watch('onSegmentChanged') segment: number = 0;
  @State items: MailItem[] = [];
  @State fabShrink: boolean = false;
  @State searchMode: boolean = false;
  @State searchQuery: string = '';
  @State insight: AiInsight = new AiInsight();
  @State private showMovePicker: boolean = false;
  @State private moveFolders: FolderInfo[] = [];
  @State private moving: boolean = false;
  private moveMailId: string = '';
  private moveAccountId: string = '';
  @State aiMode: string = '规则提取';
  onOpenMail: (id: string) => void = (id: string): void => {};
  onCompose: () => void = (): void => {};
  onAddAccount: () => void = (): void => {};
  listScroller: Scroller = new Scroller();
  private lastFirst: number = -1;
  private matOn: boolean = false;
  private aiSourceKey: string = '';
  private aiRun: number = 0;

  aboutToAppear(): void {
    this.matOn = GlassMaterial.supported();
    console.info(`PureMail immersiveMat supported=${this.matOn} level=${uiMaterial.getGlobalMaterialLevel()}`);
    this.reload();
  }

  aboutToDisappear(): void {
    this.aiRun++;
    this.aiSourceKey = '';
  }

  private onInsightsChanged(): void {
    this.aiRun++;
    this.aiSourceKey = '';
    this.reload();
  }

  private onTick(propName: string): void {
    this.reload();
  }

  private onFolderChange(propName: string): void {
    this.reload();
  }

  private onSegmentChanged(propName: string): void {
    this.reload();
  }

  private mat(): uiMaterial.Material | undefined {
    return this.matOn ? GlassMaterial.button() : undefined;
  }

  private headerHeight(): number {
    let h: number = 8;
    if (this.searchMode) {
      h += 46;
    }
    return h;
  }

  private reload(): void {
    let all: MailItem[] = MockData.mailsByFolder(this.currentFolder, this.accountId);
    if (this.currentFolder === 'inbox') {
      if (this.insightsEnabled) this.startLocalAnalysis(all);
      const classified: MailItem[] = [];
      for (let i = 0; i < all.length; i++) {
        const m: MailItem = all[i];
        const isFocused: boolean = this.insightsEnabled ?
          MailClassifier.isFocused(m) : m.inferenceClassification.toLowerCase() !== 'other';
        if ((this.segment === 0 && isFocused) || (this.segment === 1 && !isFocused)) {
          classified.push(m);
        }
      }
      all = classified;
    }
    if (this.onlyUnread) {
      const unread: MailItem[] = [];
      for (let i = 0; i < all.length; i++) {
        if (!all[i].isRead) {
          unread.push(all[i]);
        }
      }
      all = unread;
    }
    if (this.insightsEnabled) {
      for (const mail of all) mail.category = MailClassifier.category(mail);
      this.insight = MailAi.insight(all);
    }
    this.items = MailAi.search(all, this.searchQuery);
  }

  private startLocalAnalysis(mails: MailItem[]): void {
    if (mails.length === 0) return;
    const ids: string[] = [];
    for (let i = 0; i < mails.length; i++) ids.push(mails[i].id);
    const sourceKey: string = `${this.accountId}:${ids.join('|')}`;
    if (sourceKey === this.aiSourceKey) return;
    this.aiSourceKey = sourceKey;
    const run: number = ++this.aiRun;
    const isCurrent = (): boolean => this.insightsEnabled && this.aiRun === run;
    this.aiMode = '端侧模型检查中';
    LocalMailAi.analyze(mails, isCurrent, (): void => {
      this.aiMode = 'HarmonyOS 端侧 AI 分析中';
    }).then((available: boolean): void => {
      if (!isCurrent()) return;
      this.aiMode = available ? 'HarmonyOS 端侧 AI' : '本地规则提取';
      if (this.currentFolder === 'inbox' && this.accountId.length > 0) {
        this.reload();
      }
    }).catch((): void => {
      if (!isCurrent()) return;
      this.aiMode = '本地规则提取';
    });
  }

  private toggleSearch(): void {
    animateTo({ curve: Curve.Friction, duration: 220 }, () => {
      this.searchMode = !this.searchMode;
      if (!this.searchMode) {
        this.searchQuery = '';
      }
      this.reload();
    });
  }

  private onSearchTick(propName: string): void {
    this.toggleSearch();
  }

  private archiveMail(m: MailItem): void {
    m.folder = 'archive';
    MailActions.archive(MockData.findAccountById(m.accountId), m);
    this.getUIContext().getPromptAction().showToast({ message: '已归档' });
    this.reload();
  }

  private deleteMail(m: MailItem): void {
    const permanent: boolean = MockData.trashMail(m.id);
    MailActions.delete(MockData.findAccountById(m.accountId), m, permanent);
    this.getUIContext().getPromptAction().showToast({ message: permanent ? '已彻底删除' : '已移入已删除邮件' });
    this.reload();
  }

  private toggleUnread(m: MailItem): void {
    m.isRead = !m.isRead;
    MailActions.markRead(MockData.findAccountById(m.accountId), m, m.isRead);
    this.reload();
  }

  private openMovePicker(mail: MailItem): void {
    if (this.moving) return;
    const account: MailAccount | undefined = MockData.findAccountById(mail.accountId);
    if (account?.oauthProvider !== 'microsoft' || mail.serverId.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '邮件同步到服务器后才能移动，请先刷新' });
      return;
    }
    const cached: FolderInfo[] = Folders.cached(account.id);
    const available: Set<string> = new Set<string>(cached.map((folder: FolderInfo): string => folder.key));
    this.moveFolders = Folders.forAccount(account.id).filter((folder: FolderInfo): boolean =>
      folder.key !== Folders.STARRED && folder.key !== mail.folder &&
      (available.size === 0 || available.has(folder.key)));
    if (this.moveFolders.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '暂无其他可移动到的文件夹' });
      return;
    }
    this.moveMailId = mail.id;
    this.moveAccountId = account.id;
    this.showMovePicker = true;
  }

  private async moveMail(folder: FolderInfo): Promise<void> {
    if (this.moving) return;
    this.moving = true;
    const mailId: string = this.moveMailId;
    try {
      const saved: boolean = await MailSync.withMailboxWrite(this.moveAccountId,
        (): Promise<boolean> => MailActions.moveToFolder(mailId, folder.key));
      this.showMovePicker = false;
      this.reload();
      this.getUIContext().getPromptAction().showToast({
        message: saved ? '已移动到「' + folder.label + '」' : '已在服务器移动，缓存将在下次同步更新'
      });
    } catch (error) {
      const detail: string = error instanceof Error ? error.message : '请稍后重试';
      this.getUIContext().getPromptAction().showToast({ message: '移动失败：' + detail });
    } finally {
      this.moving = false;
    }
  }

  @Builder
  private movePicker() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(this.moving ? '正在移动邮件…' : '移动到文件夹')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_main'))
        if (this.moving) {
          LoadingProgress().width(18).height(18).color(this.accentColor)
        }
      }
      .width('100%')
      .padding({ left: 18, right: 48, top: 12, bottom: 8 })
      List({ space: 4 }) {
        ForEach(this.moveFolders, (folder: FolderInfo) => {
          ListItem() {
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.folder'))
                .fontSize(19)
                .fontColor([$r('app.color.text_main')])
              Text(folder.label)
                .fontSize(15)
                .fontColor($r('app.color.text_main'))
                .maxLines(2)
              Blank()
            }
            .width('100%')
            .constraintSize({ minHeight: 46 })
            .padding({ left: 12 + Math.min(8, folder.depth) * 14, right: 12, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor($r('app.color.card_bg'))
            .enabled(!this.moving)
            .onClick((): void => { this.moveMail(folder); })
          }
        }, (folder: FolderInfo) => folder.key)
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 14, right: 14, bottom: SafeArea.bottomVp() + 8 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      List({ space: 8, scroller: this.listScroller }) {
        ListItem() {
          Column()
            .height(this.headerHeight() + 4)
        }

        if (this.insightsEnabled && this.currentFolder === 'inbox' && this.segment === 0 && !this.searchMode &&
          this.items.length > 0) {
          ListItem() {
            AiInsightCard({
              summary: this.insight.summary,
              todos: this.insight.todos,
              aiMode: this.aiMode,
              onOpen: (id: string): void => {
                this.onOpenMail(id);
              }
            })
          }
        }
        ForEach(this.items, (m: MailItem) => {
          ListItem() {
            MailCard({ mail: m, onOpen: (id: string): void => {
              this.onOpenMail(id);
            } })
          }
          .swipeAction({
            end: { builder: (): void => {
              this.swipeEnd(m);
            } },
            start: { builder: (): void => {
              this.swipeStart(m);
            } },
            edgeEffect: SwipeEdgeEffect.Spring
          })
        }, (m: MailItem) => `${m.id}-${m.isRead ? 1 : 0}-${m.isStarred ? 1 : 0}`)
        if (this.items.length === 0) {
          ListItem() {
            Column({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.envelope'))
                .fontSize(36)
                .fontColor([$r('app.color.text_weak')])
              Text(this.searchQuery.length > 0 ? '没有匹配的邮件' :
                (MockData.accounts.length === 0 ? '还没有邮箱账户' :
                  (this.syncing ? '正在同步邮件…' :
                    (this.currentFolder === 'inbox' ?
                      (this.segment === 0 ? '重点收件箱暂无邮件' : '其他邮件暂无内容') : '还没有同步到邮件'))))
                .fontSize(13)
                .fontColor($r('app.color.text_sec'))
              if (MockData.accounts.length > 0 && this.items.length === 0 && this.syncError.length > 0) {
                Text(`同步失败：${this.syncError}`)
                  .fontSize(11)
                  .fontColor($r('app.color.text_sec'))
                  .textAlign(TextAlign.Center)
                  .maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .padding({ left: 40, right: 40 })
                Button('重试同步')
                  .fontSize(13)
                  .height(34)
                  .backgroundColor(this.accentColor)
                  .fontColor(AccentColors.foreground(this.accentColor))
                  .onClick((): void => {
                    this.onRetrySync();
                  })
                if (this.syncError.indexOf('登录') >= 0 || this.syncError.indexOf('授权') >= 0 ||
                  this.syncError.indexOf('凭证') >= 0) {
                  Button('重新登录')
                    .fontSize(13)
                    .height(34)
                    .backgroundColor($r('app.color.input_bg'))
                    .fontColor(this.accentColor)
                    .onClick((): void => {
                      this.onReauth();
                    })
                }
              }
              if (MockData.accounts.length === 0 && this.searchQuery.length === 0) {
                Button('添加账户')
                  .buttonStyle(ButtonStyleMode.EMPHASIZED)
                  .backgroundColor(this.accentColor)
                  .fontColor(AccentColors.foreground(this.accentColor))
                  .controlSize(ControlSize.NORMAL)
                  .margin({ top: 4 })
                  .onClick(() => {
                    this.onAddAccount();
                  })
              }
            }
            .width('100%')
            .padding({ top: 20 })
          }
        }
        ListItem() {
          Column()
            .height(120 + SafeArea.bottomVp())
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 12, right: 12 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .chainAnimation(true)
      .onScrollIndex((first: number) => {
        if (this.lastFirst >= 0 && first > this.lastFirst && first > 1) {
          this.fabShrink = true;
        } else if (first < this.lastFirst || first <= 1) {
          this.fabShrink = false;
        }
        this.lastFirst = first;
      }
      )

      Column() {
        if (this.searchMode) {
          Row({ space: 10 }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(15)
                .fontColor([$r('app.color.text_sec')])
              TextInput({ placeholder: '搜索主题、发件人或正文', text: this.searchQuery })
                .onChange((v: string) => {
                  this.searchQuery = v;
                  this.reload();
                })
                .placeholderColor($r('app.color.text_weak'))
                .fontColor($r('app.color.text_main'))
                .fontSize(13)
                .backgroundColor(Color.Transparent)
                .padding(0)
                .height(36)
                .layoutWeight(1)
            }
            .layoutWeight(1)
            .height(38)
            .borderRadius(19)
            .padding({ left: 14, right: 14 })
            .backgroundColor($r('app.color.input_bg'))
            .systemMaterial(this.mat())
            .shadow({ radius: 10, color: '#14000000', offsetY: 2 })

            Text('取消')
              .fontSize(13)
              .fontColor(this.accentColor)
              .onClick(() => {
                this.toggleSearch();
              })
          }
          .width('100%')
          .height(46)
          .padding({ left: 14, right: 14 })
        }

      }
      .width('100%')
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.square_and_pencil'))
          .fontSize(22)
          .fontColor([AccentColors.foreground(this.accentColor)])
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .backgroundColor(this.accentColor)
      .shadow({ radius: 16, color: AccentColors.tint(this.accentColor, '33'), offsetY: 6 })
      .scale({ x: this.fabShrink ? 0 : 1, y: this.fabShrink ? 0 : 1 })
      .opacity(this.fabShrink ? 0 : 1)
      .animation({ curve: Curve.Friction, duration: 200 })
      .position({ x: '100%', y: '100%' })
      .markAnchor({ x: 76, y: 80 + SafeArea.bottomVp() })
      .onClick(() => {
        if (!this.fabShrink) {
          this.onCompose();
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
    .bindSheet($$this.showMovePicker, this.movePicker(), {
      height: '60%',
      preferType: SheetType.BOTTOM,
      showClose: true,
      backgroundColor: $r('app.color.page_bg')
    })
  }

  @Builder
  private swipeEnd(m: MailItem) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.archivebox'))
            .fontSize(20)
            .fontColor([AccentColors.foreground(this.accentColor)])
          Text('归档')
            .fontSize(10)
            .fontColor(AccentColors.foreground(this.accentColor))
        }
      }
      .width(60)
      .height('90%')
      .borderRadius(18)
      .backgroundColor(this.accentColor)
      .onClick(() => {
        this.archiveMail(m);
      })

      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(20)
            .fontColor([Color.White])
          Text('删除')
            .fontSize(10)
            .fontColor(Color.White)
        }
      }
      .width(60)
      .height('90%')
      .borderRadius(18)
      .backgroundColor($r('app.color.danger'))
      .onClick(() => {
        this.deleteMail(m);
      })
    }
    .height('100%')
    .padding({ left: 6 })
  }

  @Builder
  private swipeStart(m: MailItem) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.envelope_badge_dot'))
            .fontSize(20)
            .fontColor([Color.White])
          Text(m.isRead ? '标未读' : '标已读')
            .fontSize(10)
            .fontColor(Color.White)
        }
      }
      .width(60)
      .height('90%')
      .borderRadius(18)
      .backgroundColor('#0E9F6E')
      .onClick(() => {
        this.toggleUnread(m);
      })

      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.folder_badge_plus'))
            .fontSize(20)
            .fontColor([Color.White])
          Text('移动')
            .fontSize(10)
            .fontColor(Color.White)
        }
      }
      .width(60)
      .height('90%')
      .borderRadius(18)
      .backgroundColor('#8A63E8')
      .onClick(() => {
        this.openMovePicker(m);
      })
    }
    .height('100%')
    .padding({ right: 6 })
  }
}
