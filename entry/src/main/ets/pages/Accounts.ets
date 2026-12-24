import { GlassMaterial } from '../common/GlassMaterial';
import { settingsMenu } from '../components/SettingsCard';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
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
    .backgroundColor($r('app.color.page_bg'))
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(),
      content: {
        menu: settingsMenu(this.pageInfos),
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
