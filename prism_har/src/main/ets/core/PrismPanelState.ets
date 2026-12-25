/**
 * 面板的全局状态。用静态字段加监听回调做跨组件同步，
 * 不走 AppStorage，避免与宿主的存储键冲突。
 */
/** 窗口尺寸，单位 px。 */
export interface ScreenSize {
  wpx: number;
  hpx: number;
}

export class PrismPanelState {
  private static open: boolean = false;
  private static grid: boolean = false;
  private static select: boolean = false;
  private static listeners: Array<() => void> = [];
  private static screen: ScreenSize = { wpx: 0, hpx: 0 };
  private static screenListeners: Array<(s: ScreenSize) => void> = [];

  /** 面板是否展开。 */
  static isOpen(): boolean {
    return PrismPanelState.open;
  }

  /**
     * 改展开状态并通知监听者。值没变时直接返回，避免无意义刷新。
     * 遍历前先复制一份列表，防止回调里增删监听导致漏调或越界。
     */
  static setOpen(value: boolean): void {
    if (PrismPanelState.open === value) {
      return;
    }
    PrismPanelState.open = value;
    const snapshot: Array<() => void> = PrismPanelState.listeners.slice(0);
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i]();
    }
  }

  /** 网格线是否显示。 */
  static isGrid(): boolean {
    return PrismPanelState.grid;
  }

  /** 改网格线开关并通知监听者。 */
  static setGrid(value: boolean): void {
    if (PrismPanelState.grid === value) {
      return;
    }
    PrismPanelState.grid = value;
    const snapshot: Array<() => void> = PrismPanelState.listeners.slice(0);
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i]();
    }
  }

  /** 订阅状态变化，重复订阅会被忽略。 */
  static subscribe(listener: () => void): void {
    if (PrismPanelState.listeners.indexOf(listener) >= 0) {
      return;
    }
    PrismPanelState.listeners.push(listener);
  }

  /** 是否处于「点选节点」模式。 */
  static isSelect(): boolean {
    return PrismPanelState.select;
  }

  /**
     * 切换点选模式。点选与网格线互斥，打开点选会先关掉网格线。
     */
  static setSelect(value: boolean): void {
    if (value) {
      PrismPanelState.setGrid(false);
    }
    if (PrismPanelState.select === value) {
      return;
    }
    PrismPanelState.select = value;
    const snapshot: Array<() => void> = PrismPanelState.listeners.slice(0);
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i]();
    }
  }

  /** 取消订阅。 */
  static unsubscribe(listener: () => void): void {
    const idx: number = PrismPanelState.listeners.indexOf(listener);
    if (idx >= 0) {
      PrismPanelState.listeners.splice(idx, 1);
    }
  }

  /** 复位所有状态并清空监听列表。 */
  static reset(): void {
    PrismPanelState.setOpen(false);
    PrismPanelState.setGrid(false);
    PrismPanelState.setSelect(false);
    PrismPanelState.listeners = [];
    PrismPanelState.screenListeners = [];
    PrismPanelState.screen = { wpx: 0, hpx: 0 };
  }

  /** 当前窗口尺寸。 */
  static getScreen(): ScreenSize {
    return PrismPanelState.screen;
  }

  /**
     * 更新窗口尺寸。非正数（窗口尚未测量完）和与当前值相同的都会被忽略。
     */
  static setScreen(wpx: number, hpx: number): void {
    if (wpx <= 0 || hpx <= 0) {
      return;
    }
    if (PrismPanelState.screen.wpx === wpx && PrismPanelState.screen.hpx === hpx) {
      return;
    }
    PrismPanelState.screen = { wpx: wpx, hpx: hpx };
    const snapshot: Array<(s: ScreenSize) => void> = PrismPanelState.screenListeners.slice(0);
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](PrismPanelState.screen);
    }
  }

  /** 订阅尺寸变化，悬浮球据此重新吸附。 */
  static subscribeScreen(listener: (s: ScreenSize) => void): void {
    if (PrismPanelState.screenListeners.indexOf(listener) >= 0) {
      return;
    }
    PrismPanelState.screenListeners.push(listener);
  }

  /** 取消尺寸订阅。 */
  static unsubscribeScreen(listener: (s: ScreenSize) => void): void {
    const idx: number = PrismPanelState.screenListeners.indexOf(listener);
    if (idx >= 0) {
      PrismPanelState.screenListeners.splice(idx, 1);
    }
  }
}
