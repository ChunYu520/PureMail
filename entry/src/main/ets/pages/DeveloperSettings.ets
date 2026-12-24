import { HdsNavDestination } from '@kit.UIDesignKit';
import { DeveloperPreference } from '../common/DeveloperPreference';
import { GlassMaterial } from '../common/GlassMaterial';
import { SettingsCard, settingsMenu } from '../components/SettingsCard';
import { NavigationBack } from '../core/common/NavigationBack';

@Builder
export function DeveloperSettingsBuilder() {
  DeveloperSettings()
}

@Component
struct DeveloperSettings {
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State private enterpriseLogin: boolean = false;
  @State private ready: boolean = false;
  @State private saving: boolean = false;

  aboutToAppear(): void {
    this.loadPreference();
  }

  private async loadPreference(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) throw new Error('缺少应用上下文');
      this.enterpriseLogin = await DeveloperPreference.enterpriseLogin(context);
      this.ready = true;
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '无法读取设置，请重新进入' });
    }
  }

  private async changeLogin(enabled: boolean): Promise<void> {
    if (!this.ready || this.saving || enabled === this.enterpriseLogin) return;
    this.saving = true;
    this.enterpriseLogin = enabled;
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) throw new Error('缺少应用上下文');
      await DeveloperPreference.setEnterpriseLogin(context, enabled);
    } catch (_) {
      this.enterpriseLogin = !enabled;
      this.getUIContext().getPromptAction().showToast({ message: '保存失败，请重试' });
    } finally {
      this.saving = false;
    }
  }

  build() {
    HdsNavDestination() {
      Column() {
        SettingsCard({
          title: '启用企业 Client ID',
          subtitle: '开启后，新登录和重新授权使用 Microsoft 工作或学校账户。已登录账户不受影响。',
          kind: 'switch',
          checked: this.enterpriseLogin,
          onToggle: (enabled: boolean): void => { this.changeLogin(enabled); }
        })
          .enabled(this.ready && !this.saving)
      }
      .width('100%')
      .height('100%')
      .padding(12)
    }
    .backgroundColor($r('app.color.page_bg'))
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
        title: { mainTitle: '开发者设置' }
      }
    })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
