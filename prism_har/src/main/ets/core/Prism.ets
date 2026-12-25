/**
 * 对外总入口。宿主只需在 EntryAbility 里调一次 Prism.init()，其余都由这里调度：
 * 校验构建类型、应用配置、绑定上下文、启动崩溃监听与网络拦截、按需挂载悬浮球。
 */
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { PrismGuard } from './PrismGuard';
import { PrismConfig, PrismOptions } from './PrismConfig';
import { PrismState } from './PrismState';
import { PrismPanelState } from './PrismPanelState';
import { CrashWatcher } from './CrashWatcher';
import { CrashStore } from '../provider/CrashStore';
import { PerfProvider } from '../provider/PerfProvider';
import { NetStore } from '../provider/NetStore';
import { ViewProvider } from '../provider/ViewProvider';
import { PrismNetInterceptor } from '../provider/PrismNetInterceptor';

export class Prism {
  // 已初始化标记，用于拦截重复 init，并给 show 提供时序判断
  private static inited: boolean = false;
  // 挂载重试的定时器 id，-1 表示当前没有在重试
  private static mountTimer: number = -1;

  /**
     * 初始化。面板挂载会自己等 UIContext 就绪，因此放在 loadContent 前后都可以。
     * @param context UIAbility 上下文，用于取沙箱路径与 bundleInfo
     * @param windowStage 主窗口，用于取 UIContext 并监听尺寸变化
     * @param options 可选的模块开关，不传则用默认配置
     */
  static init(context: common.UIAbilityContext, windowStage: window.WindowStage,
    options?: PrismOptions): void {
    if (Prism.inited) {
      console.warn('[Prism] 重复初始化已忽略');
      return;
    }

    // release 包直接抛错中断，防止误集成
    PrismGuard.assertDebugOnly();

    PrismConfig.apply(options);
    PrismPanelState.reset();
    PrismState.bindContext(context, windowStage);

    if (PrismConfig.modules.crash) {
      CrashWatcher.start(context);
    }

    PrismNetInterceptor.start();

    Prism.inited = true;
    // mountOnStart 为 false 时由宿主自己决定何时 show()
    if (PrismConfig.mountOnStart) {
      Prism.mountWithRetry(0);
    }
  }

  /**
     * 挂载失败就重试：ability 刚起来时 UIContext 可能还没就绪。
     * 每 100ms 试一次，最多 20 次（约 2 秒）后放弃并留日志。
     */
  private static mountWithRetry(attempt: number): void {
    if (!Prism.inited) {
      return;
    }
    if (PrismState.mountPanel()) {
      Prism.mountTimer = -1;
      return;
    }
    if (attempt >= 20) {
      console.warn('[Prism] 面板容器挂载失败：UIContext 在 2s 内未就绪');
      Prism.mountTimer = -1;
      return;
    }
    Prism.mountTimer = setTimeout(() => {
      Prism.mountTimer = -1;
      Prism.mountWithRetry(attempt + 1);
    }, 100);
  }

  /** 展开面板。未初始化或 UIContext 未就绪时打印原因并忽略。 */
  static show(): void {
    if (!Prism.showable()) {
      return;
    }
    PrismPanelState.setOpen(true);
  }

  /** 收起面板。 */
  static hide(): void {
    PrismPanelState.setOpen(false);
  }

  /** 悬浮球点击走这里：在展开与收起之间切换。 */
  static toggle(): void {
    if (!Prism.showable()) {
      return;
    }
    PrismPanelState.setOpen(!PrismPanelState.isOpen());
  }

  /**
     * 判断此刻能否操作面板，并把不能的原因写进日志，免得宿主排查时一头雾水。
     */
  private static showable(): boolean {
    if (!Prism.inited) {
      console.warn('[Prism] 已 disable/destroy，请重新调用 Prism.init() 后再 show()');
      return false;
    }
    if (!PrismState.mountPanel()) {
      console.warn('[Prism] UIContext 尚未就绪（loadContent 可能还没完成），面板暂不可用');
      return false;
    }
    return true;
  }

  /** 面板当前是否展开。 */
  static isOpen(): boolean {
    return PrismPanelState.isOpen();
  }

  /**
     * 彻底关闭：停掉所有监听与定时器、摘掉浮层、清空配置。
     * 调用后需要重新 init 才能再使用。
     */
  static destroy(): void {
    Prism.inited = false;
    if (Prism.mountTimer >= 0) {
      clearTimeout(Prism.mountTimer);
      Prism.mountTimer = -1;
    }
    PerfProvider.reset();
    PrismNetInterceptor.stop();
    NetStore.reset();
    CrashWatcher.stop();
    PrismState.reset();
    PrismPanelState.reset();
    PrismConfig.reset();
  }

  /**
     * 比 destroy 更彻底：连崩溃记录与视图缓存一起清掉，用于调试结束、还原环境。
     */
  static disable(): void {
    Prism.destroy();
    CrashStore.reset();
    ViewProvider.clearCache();
  }
}
