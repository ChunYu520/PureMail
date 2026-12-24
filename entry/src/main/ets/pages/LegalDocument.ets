import { GlassMaterial } from '../common/GlassMaterial';
import { settingsMenu } from '../components/SettingsCard';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { LegalDocumentView } from '../components/LegalDocumentView';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';

@Builder
export function LegalDocumentBuilder() {
  LegalDocument()
}

@Component
struct LegalDocument {
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State document: string = '';

  build() {
    HdsNavDestination() {
      Column() {
        if (this.document.length > 0) {
          LegalDocumentView({ isPrivacy: this.document === 'privacy' })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: SafeArea.bottomVp() })
      .backgroundColor($r('app.color.card_bg'))
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(false),
      content: {
        menu: settingsMenu(this.pageInfos),
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { NavigationBack.pop(this.pageInfos); }
        },
        title: {
          mainTitle: this.document === 'terms' ? '使用条款' : '隐私政策'
        }
      }
    })
    .onReady((context: NavDestinationContext) => {
      this.document = context.pathInfo.param === 'terms' ? 'terms' : 'privacy';
    })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
