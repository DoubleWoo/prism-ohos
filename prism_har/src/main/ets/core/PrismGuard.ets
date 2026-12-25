/**
 * 构建类型闸门，也是第一道防线：运行期确认当前包是 debug，否则拒绝初始化。
 * 读不到 bundleInfo 时同样拒绝——宁可工具不可用，也不能让 release 包带着它上线。
 */
import { bundleManager } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const TAG: string = 'PrismGuard';

export class PrismGuard {
  /**
     * 校验不通过直接抛异常，由 init 的调用方感知并中断启动流程。
     * 失败时会打印醒目的大段日志，直接说明怎么移除依赖。
     */
  static assertDebugOnly(): void {
    let isDebug: boolean = true;

    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      isDebug = info.appInfo.debug;
    } catch (e) {
      const err = e as BusinessError;
      console.error(`${TAG} 无法读取 bundleInfo(code=${err.code})，拒绝初始化以防 release 漏出`);
      throw new Error('[Prism] Unable to verify build type. Release build is forbidden.');
    }

    if (!isDebug) {
      console.error(
        '\n========================================\n' +
        '[Prism] 检测到 RELEASE 构建，已拒绝初始化。\n' +
        'Prism 仅允许在 debug 包中使用。\n' +
        '请从 oh-package.json5 移除 @prism/ohos 后重新构建。\n' +
        '========================================\n'
      );
      throw new Error('[Prism] Release build is forbidden.');
    }
  }
}
