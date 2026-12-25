/**
 * 浮层挂载器。用 OverlayManager 把悬浮球挂到当前窗口最上层，
 * 不占宿主页面结构，也不插进任何 @Entry 组件树。
 */
import { UIContext, ComponentContent, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { FloatPanelBuilder } from '../float/FloatContainer';
import { PrismPanelState } from './PrismPanelState';
import { Logger } from '../utils/Logger';

export class PrismState {
  // UIAbility 上下文，各模块取沙箱路径时用
  static context: common.UIAbilityContext | null = null;
  // 主窗口的 UIContext，Overlay 挂载必须用它
  static uiContext: UIContext | null = null;
  // 浮层是否已经挂上去
  static mounted: boolean = false;
  private static windowStage: window.WindowStage | null = null;
  private static panelContent: ComponentContent<Object> | null = null;
  private static win: window.Window | null = null;
  private static sizeCb: ((size: window.Size) => void) | null = null;
  private static sizeBound: boolean = false;

  /** init 时绑定上下文，并立刻尝试取一次 UIContext。 */
  static bindContext(ctx: common.UIAbilityContext, windowStage: window.WindowStage): void {
    PrismState.context = ctx;
    PrismState.windowStage = windowStage;
    PrismState.ensureUIContext();
  }

  /**
     * 惰性取 UIContext。ability 刚启动时主窗口可能还没建好，
     * 所以每次挂载前都试一次，取到后缓存起来。
     */
  static ensureUIContext(): boolean {
    if (PrismState.uiContext !== null) {
      return true;
    }
    const ws: window.WindowStage | null = PrismState.windowStage;
    if (ws === null) {
      return false;
    }
    try {
      const ui: UIContext = ws.getMainWindowSync().getUIContext();
      if (ui !== null && ui !== undefined) {
        PrismState.uiContext = ui;
        return true;
      }
    } catch (e) {
    }
    return false;
  }

  /**
     * 把悬浮球挂到窗口最上层。已经挂过就直接返回成功，可重复调用。
     * ComponentContent 只创建一次并复用，避免反复建组件树。
     */
  static mountPanel(): boolean {
    if (!PrismState.ensureUIContext()) {
      return false;
    }
    const ctx: UIContext | null = PrismState.uiContext;
    if (ctx === null) {
      return false;
    }

    if (PrismState.panelContent === null) {
      PrismState.panelContent = new ComponentContent(
        ctx, wrapBuilder(FloatPanelBuilder), new Object());
    }

    if (!PrismState.mounted) {
      try {
        ctx.getOverlayManager().addComponentContent(PrismState.panelContent);
        PrismState.mounted = true;
        PrismState.bindWindowSize();
      } catch (e) {
        console.error('[Prism] addComponentContent(panel) 失败', e);
        return false;
      }
    }
    return true;
  }

  /**
     * 监听窗口尺寸变化（旋转、分屏、折叠屏展开），让悬浮球重新吸附到边缘，
     * 并立刻同步一次当前尺寸。
     */
  private static bindWindowSize(): void {
    if (PrismState.sizeBound) {
      return;
    }
    const ws: window.WindowStage | null = PrismState.windowStage;
    if (ws === null) {
      return;
    }
    try {
      const win: window.Window = ws.getMainWindowSync();
      const cb = (size: window.Size): void => {
        PrismPanelState.setScreen(size.width, size.height);
      };
      win.on('windowSizeChange', cb);
      PrismState.win = win;
      PrismState.sizeCb = cb;
      PrismState.sizeBound = true;

      const rect: window.Rect = win.getWindowProperties().windowRect;
      PrismPanelState.setScreen(rect.width, rect.height);
    } catch (e) {
      Logger.warn('窗口尺寸监听注册失败，球位置将不跟随旋转/分屏', e);
    }
  }

  /** 注销尺寸监听。 */
  private static unbindWindowSize(): void {
    if (PrismState.win !== null && PrismState.sizeCb !== null) {
      try {
        PrismState.win.off('windowSizeChange', PrismState.sizeCb);
      } catch (e) {
      }
    }
    PrismState.win = null;
    PrismState.sizeCb = null;
    PrismState.sizeBound = false;
  }

  /**
     * 摘掉浮层。窗口已销毁时 removeComponentContent 会抛错，这里吞掉——
     * 那种情况下浮层会随窗口一起被系统回收。
     */
  static unmountPanel(): void {
    if (!PrismState.mounted || PrismState.panelContent === null) {
      return;
    }
    const ctx: UIContext | null = PrismState.uiContext;
    if (ctx !== null) {
      try {
        ctx.getOverlayManager().removeComponentContent(PrismState.panelContent);
      } catch (e) {
        console.warn('[Prism] 浮层未显式摘除（UIContext 已随窗口销毁，浮层由系统一并回收）', e);
      }
    }
    PrismState.mounted = false;
    PrismState.panelContent = null;
  }

  /** 完全复位：摘浮层 + 注销尺寸监听。 */
  static reset(): void {
    PrismState.unmountPanel();
    PrismState.unbindWindowSize();
  }
}
