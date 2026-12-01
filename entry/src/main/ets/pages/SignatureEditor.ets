import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SettingsStore } from '../common/SettingsStore';
import { SignatureEditorParams } from '../common/RouteParams';
import { AccentColors } from '../common/AccentColors';

@Builder
export function SignatureEditorBuilder() {
  SignatureEditor()
}

@Component
struct SignatureEditor {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State signatureId: string = '';
  @State title: string = '';
  @State content: string = '';
  private onSaved: (() => void) | null = null;

  private close(): void {
    NavigationBack.pop(this.pageInfos);
  }

  private save(): void {
    const title: string = this.title.trim();
    if (title.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入签名名称' });
      return;
    }
    if (this.signatureId.length === 0) {
      SettingsStore.addSignature(title, this.content.trim());
    } else {
      SettingsStore.updateSignature(this.signatureId, title, this.content.trim());
    }
    if (this.onSaved !== null) {
      this.onSaved();
    }
    this.close();
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 16 }) {
          Row() {
            Text(this.signatureId.length === 0 ? '新建签名' : '编辑签名')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_main'))
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(18)
              .fontColor([$r('app.color.text_sec')])
              .width(36)
              .height(36)
              .onClick(() => this.close())
          }
          .width('100%')

          TextInput({ text: this.title, placeholder: '签名名称（如：工作签名）' })
            .width('100%')
            .height(48)
            .fontSize(16)
            .backgroundColor($r('app.color.input_bg'))
            .borderRadius(14)
            .placeholderColor($r('app.color.placeholder'))
            .onChange((value: string) => {
              this.title = value;
            })

          TextArea({ text: this.content, placeholder: '签名内容，将附加在邮件末尾' })
            .width('100%')
            .height(160)
            .fontSize(15)
            .backgroundColor($r('app.color.input_bg'))
            .borderRadius(14)
            .placeholderColor($r('app.color.placeholder'))
            .onChange((value: string) => {
              this.content = value;
            })

          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .buttonStyle(ButtonStyleMode.NORMAL)
              .controlSize(ControlSize.NORMAL)
              .fontColor($r('app.color.text_main'))
              .onClick(() => this.close())
            Button('保存')
              .layoutWeight(1)
              .buttonStyle(ButtonStyleMode.EMPHASIZED)
              .backgroundColor(this.accentColor)
              .fontColor(AccentColors.foreground(this.accentColor))
              .controlSize(ControlSize.NORMAL)
              .onClick(() => this.save())
          }
          .width('100%')
        }
        .width('90%')
        .constraintSize({ maxWidth: 520 })
        .padding(20)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(24)
        .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      }
      .width('100%')
      .height('100%')
    }
    .mode(NavDestinationMode.DIALOG)
    .hideTitleBar(true)
    .onReady((context: NavDestinationContext) => {
      const params = context.pathInfo.param as SignatureEditorParams;
      if (params !== null && params !== undefined) {
        this.signatureId = params.signatureId;
        this.title = params.title;
        this.content = params.content;
        this.onSaved = params.onSaved;
      }
    })
    .onBackPressed((): boolean => {
      this.close();
      return true;
    })
  }
}
