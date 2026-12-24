// PureMail · PM-HM-04 独立写信窗口页。窗口内草稿/输入/编辑器状态独立。
import { common } from '@kit.AbilityKit';
import { HdsNavigation } from '@kit.UIDesignKit';
import { ComposeParams } from '../core/common/RouteParams';
import { AccountStore } from '../core/common/AccountStore';
import { MockData } from '../core/model/MailModels';
import { ComposeDraftStore } from '../core/common/harmony/ComposeDraftStore';
import { WindowKind, WindowRegistry, WindowRequest } from '../core/common/harmony/WindowIntent';

@Entry
@Component
struct ComposeWindow {
  @Provide('pageInfos') pageInfos: NavPathStack = new NavPathStack();
  @LocalStorageProp('windowRequestId') windowRequestId: string = '';
  @LocalStorageProp('windowKind') windowKind: string = 'compose';
  private context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
  private pending: ComposeParams | null = null;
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
      await ComposeDraftStore.init(this.context);
      const req: WindowRequest | null = this.request();
      if (req === null || req.kind !== WindowKind.Compose) {
        this.getUIContext().getPromptAction().showToast({ message: '无法打开独立写信窗口' });
        this.context.terminateSelf();
        return;
      }
      const params: ComposeParams = {
        subject: '',
        accountId: req.accountId,
        draftId: req.draftId,
        standalone: true,
        freshCompose: req.draftId.length === 0
      };
      this.pending = params;
      setTimeout((): void => { this.tryPush(); }, 0);
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '无法读取独立窗口草稿' });
    } finally {
      this.preparing = false;
    }
  }

  private tryPush(): void {
    if (this.opened || this.pending === null) return;
    this.opened = true;
    this.pageInfos.pushPathByName('Compose', this.pending);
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
