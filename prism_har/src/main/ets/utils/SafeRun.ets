/**
 * 采集熔断器。所有采集动作都包一层，出错只记日志并返回兜底值，
 * 绝不让异常冒泡到宿主进程——工具挂掉不能连累被调试的应用。
 */
export class SafeRun {
  /**
     * @param module 模块名，仅用于日志定位
     * @param fn 采集逻辑
     * @param fallback 出错时返回的兜底值，需与 fn 的返回值同类型
     */
  static run<T>(module: string, fn: () => T, fallback: T): T {
    try {
      return fn();
    } catch (e) {
      console.warn(`[Prism][${module}] 采集失败，已熔断`, e);
      return fallback;
    }
  }
}
