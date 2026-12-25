/**
 * 空实现包。release 构建用它替代 @prism/ohos：
 * 接口完全一致、内部什么都不做，宿主调用点不用改，产物里也不含任何采集代码。
 */
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export interface PrismModules {
  view?: boolean;
  data?: boolean;
  file?: boolean;
  crash?: boolean;
  perf?: boolean;
  net?: boolean;
  system?: boolean;
}

export interface ResolvedModules {
  view: boolean;
  data: boolean;
  file: boolean;
  crash: boolean;
  perf: boolean;
  net: boolean;
  system: boolean;
}

export interface PrismOptions {
  mountOnStart?: boolean;
  modules?: PrismModules;
}

export class PrismConfig {
  static mountOnStart: boolean = true;
  static modules: ResolvedModules = {
    view: true,
    data: false,
    file: false,
    crash: true,
    perf: false,
    net: false,
    system: false
  };
}

export interface PrismModule {
  readonly id: string;
  readonly title: string;
  onAttach(): void;
  onDetach(): void;
  refresh(): void;
}

/**
 * 与正式实现同名同签名的空壳。所有方法都是空函数，isOpen 恒为 false。
 */
export class Prism {
  static init(context: common.UIAbilityContext, windowStage: window.WindowStage,
    options?: PrismOptions): void {
  }

  static show(): void {
  }

  static hide(): void {
  }

  static toggle(): void {
  }

  static isOpen(): boolean {
    return false;
  }

  static onForeground(): void {
  }

  static onBackground(): void {
  }

  static destroy(): void {
  }

  static disable(): void {
  }
}

export interface PrismInterceptorStatus {
  supported: boolean;
  apiLevel: number;
  active: boolean;
  patched: boolean;
}

export class PrismNetInterceptor {
  static start(): void {
  }

  static stop(): void {
  }

  /** 恒返回「不支持」状态，即使被读取也不会误报为已生效。 */
  static status(): PrismInterceptorStatus {
    const s: PrismInterceptorStatus = {
      supported: false,
      apiLevel: 0,
      active: false,
      patched: false
    };
    return s;
  }
}
