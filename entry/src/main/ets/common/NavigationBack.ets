/** Closes modal roots and pops ordinary navigation destinations. */
export class PanelRoute {
  close: () => void;

  constructor(close: () => void) {
    this.close = close;
  }
}

export class NavigationBack {
  static pop(stack: NavPathStack): boolean {
    const size: number = stack.size();
    if (size <= 0) return false;
    if (size === 1) {
      const param = stack.getParamByIndex(0) as PanelRoute | undefined;
      if (param instanceof PanelRoute) {
        param.close();
        return true;
      }
    }
    stack.pop();
    return true;
  }
}
