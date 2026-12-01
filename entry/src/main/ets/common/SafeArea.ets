import { display } from '@kit.ArkUI';

export class SafeArea {
  static topPx: number = 126;
  static bottomPx: number = 42;
  private static topVpCache: number = -1;
  private static bottomVpCache: number = -1;

  static topVp(): number {
    if (SafeArea.topVpCache < 0) {
      const d: display.Display = display.getDefaultDisplaySync();
      SafeArea.topVpCache = SafeArea.topPx / d.densityPixels;
    }
    return SafeArea.topVpCache;
  }

  static bottomVp(): number {
    if (SafeArea.bottomVpCache < 0) {
      const d: display.Display = display.getDefaultDisplaySync();
      SafeArea.bottomVpCache = SafeArea.bottomPx / d.densityPixels;
    }
    return SafeArea.bottomVpCache;
  }
}
