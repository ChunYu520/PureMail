// PureMail · PM-HM-04 独立阅读窗口页。共享账号数据，阅读状态/导航独立。
import { common } from '@kit.AbilityKit';
import { HdsNavigation } from '@kit.UIDesignKit';
import { MailDetailParams } from '../core/common/RouteParams';
import { AccountStore } from '../core/common/AccountStore';
import { MockData } from '../core/model/MailModels';
import { WindowKind, WindowRegistry, WindowRequest } from '../core/common/harmony/WindowIntent';

@Entry
@Component
struct ReaderWindow {
  @Provide('pageInfos') pageInfos: NavPathStack = new NavPathStack();
  @LocalStorageProp('windowRequestId') windowRequestId: string = '';
  @LocalStorageProp('windowKind') windowKind: string = 'read';
  private context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
  private pending: MailDetailParams | null = null;
  private opened: boolean = false;
  private preparing: boolean = false;

  aboutToAppear(): void {
    this.prepare();
  }

  private request(): WindowRequest | null {
    const fromStorage: WindowRequest | null = WindowRegistry.get(this.windowRequestId);
    return fromStorage !== null ? fromStorage : WindowRegistry.takeLast();
  }

  private async prepare(): Promise<void> {
    if (this.preparing || this.opened) return;
    this.preparing = true;
    try {
      await AccountStore.init(this.context);
      MockData.clearDemoData();
      const req: WindowRequest | null = this.request();
      if (req === null || req.kind !== WindowKind.Read) {
        this.getUIContext().getPromptAction().showToast({ message: '无法打开独立阅读窗口' });
        this.context.terminateSelf();
        return;
      }
      const mail = MockData.findMailById(req.mailId);
      if (!mail || mail.accountId !== req.accountId) {
        this.getUIContext().getPromptAction().showToast({ message: '邮件不在该账号中，无法在独立窗口打开' });
        this.context.terminateSelf();
        return;
      }
      const params: MailDetailParams = {
        mailId: req.mailId,
        accountId: req.accountId,
        standalone: true,
        onChanged: (): void => {}
      };
      this.pending = params;
      setTimeout((): void => { this.tryPush(); }, 0);
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '无法读取独立窗口邮件' });
    } finally {
      this.preparing = false;
    }
  }

  private tryPush(): void {
    if (this.opened || this.pending === null) return;
    this.opened = true;
    this.pageInfos.pushPathByName('MailDetail', this.pending);
  }

  build() {
    HdsNavigation(this.pageInfos) {
      Column()
        .width('100%')
        .height('100%')
        .onAppear((): void => { this.tryPush(); })
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
