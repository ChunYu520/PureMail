import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { AccountsTab } from '../components/AccountsTab';

@Builder
export function AccountsBuilder() {
  Accounts()
}

@Component
struct Accounts {
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State tick: number = 0;
  private scroller: Scroller = new Scroller();

  build() {
    HdsNavDestination() {
      AccountsTab({
        scroller: this.scroller,
        refreshTick: this.tick,
        onAddAccount: (): void => {
          this.pageInfos.pushPathByName('AddAccount', null, (): void => {
            this.tick = this.tick + 1;
          });
        }
      })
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
          mainTitle: '账户管理'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onShown(() => {
      this.tick = this.tick + 1;
    })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
