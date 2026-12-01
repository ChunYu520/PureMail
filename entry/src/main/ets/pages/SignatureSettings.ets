import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { MailSignature, SettingsStore } from '../common/SettingsStore';
import { SignatureEditorParams } from '../common/RouteParams';
import { AccentColors } from '../common/AccentColors';
import { MailAccount, MockData } from '../model/MailModels';

@Builder
export function SignatureSettingsBuilder() {
  SignatureSettings()
}

@Component
struct SignatureSettings {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_mail_version') @Watch('reload') mailVersion: number = 0;
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State signatures: MailSignature[] = [];
  @State defaultId: string = '';
  @State accounts: MailAccount[] = [];
  @State accountSignatures: Record<string, string> = {};
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.signatures = SettingsStore.signatures.slice();
    this.defaultId = SettingsStore.defaultSignatureId;
    this.accounts = MockData.accounts.filter((account: MailAccount): boolean => account.isReal);
    const assignments: Record<string, string> = {};
    for (const account of this.accounts) {
      assignments[account.id] = SettingsStore.accountSignatureId(account.id);
    }
    this.accountSignatures = assignments;
  }

  private signatureOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: '使用默认签名' }, { value: '不添加签名' }];
    for (const signature of this.signatures) {
      options.push({ value: signature.title });
    }
    return options;
  }

  private selectedSignature(accountId: string): number {
    const id: string = this.accountSignatures[accountId];
    if (id === SettingsStore.USE_DEFAULT_SIGNATURE) return 0;
    const index: number = this.signatures.findIndex((signature: MailSignature): boolean => signature.id === id);
    return index < 0 ? 1 : index + 2;
  }

  @Builder
  private accountRow(account: MailAccount) {
    Row({ space: 12 }) {
      Text(account.address)
        .fontSize(14)
        .fontColor($r('app.color.text_main'))
        .layoutWeight(1)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Select(this.signatureOptions())
        .selected(this.selectedSignature(account.id))
        .value(this.signatureOptions()[this.selectedSignature(account.id)].value)
        .width('44%')
        .onSelect((index: number) => {
          const id: string = index === 0 ? SettingsStore.USE_DEFAULT_SIGNATURE :
            (this.signatures[index - 2]?.id ?? '');
          SettingsStore.setAccountSignature(account.id, id);
          this.reload();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(18)
    .margin({ bottom: 10 })
  }

  private openEditor(signatureId: string, title: string, content: string): void {
    const params: SignatureEditorParams = {
      signatureId: signatureId,
      title: title,
      content: content,
      onSaved: (): void => { this.reload(); }
    };
    this.pageInfos.pushPathByName('SignatureEditor', params);
  }

  private startEdit(s: MailSignature): void {
    this.openEditor(s.id, s.title, s.content);
  }

  private removeSignature(s: MailSignature): void {
    SettingsStore.removeSignature(s.id);
    this.reload();
  }

  @Builder
  private sigRow(s: MailSignature) {
    Column() {
      Row() {
        Column({ space: 4 }) {
          Text(s.title)
            .fontSize(16)
            .fontColor($r('app.color.text_main'))
          Text(s.content.length > 0 ? s.content.replace('\n', ' ') : '（空白签名）')
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => {
          this.startEdit(s);
        })
        if (this.defaultId === s.id) {
          Text('默认')
            .fontSize(11)
            .fontColor(this.accentColor)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(AccentColors.tint(this.accentColor, '14'))
            .borderRadius(10)
            .margin({ right: 8 })
        }
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(18)
          .fontColor([$r('app.color.danger')])
          .onClick(() => {
            this.removeSignature(s);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Row() {
        Text(this.defaultId === s.id ? '当前默认签名' : '设为默认')
          .fontSize(12)
          .fontColor(this.defaultId === s.id ? $r('app.color.text_weak') : this.accentColor)
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            if (this.defaultId !== s.id) {
              SettingsStore.setDefaultSignature(s.id);
              this.reload();
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 12 })
    }
    .width('100%')
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(18)
    .margin({ bottom: 10 })
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Scroll(this.scroller) {
          Column() {
            if (this.signatures.length === 0) {
              Column({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.doc_plaintext_and_pencil'))
                  .fontSize(36)
                  .fontColor([$r('app.color.text_weak')])
                Text('还没有签名，点击下方按钮添加')
                  .fontSize(13)
                  .fontColor($r('app.color.text_sec'))
              }
              .width('100%')
              .padding({ top: 60 })
            }
            ForEach(this.signatures, (s: MailSignature) => {
              this.sigRow(s)
            }, (s: MailSignature) => `${s.id}-${s.title}-${s.content}-${this.defaultId}`)
            if (this.accounts.length > 0 && this.signatures.length > 0) {
              Text('按邮箱账户设置签名')
                .fontSize(14)
                .fontColor($r('app.color.text_sec'))
                .width('100%')
                .padding({ top: 14, bottom: 8, left: 4 })
              ForEach(this.accounts, (account: MailAccount) => {
                this.accountRow(account)
              }, (account: MailAccount) => account.id)
            }
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 12, bottom: 200 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .clip(false)

        Button('添加签名')
          .width('90%')
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .backgroundColor(this.accentColor)
          .fontColor(AccentColors.foreground(this.accentColor))
          .controlSize(ControlSize.NORMAL)
          .margin({ bottom: SafeArea.bottomVp() + 16 })
          .onClick(() => {
            this.openEditor('', '', '');
          })
      }
      .width('100%')
      .height('100%')
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        originalStyle: {
          backgroundStyle: { backgroundColor: $r('app.color.frost_top') }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.frost_bottom'),
            blurRadius: 36
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      },
      content: {
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { NavigationBack.pop(this.pageInfos); }
        },
        title: {
          mainTitle: '签名管理'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
