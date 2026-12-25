/**
 * 模块开关配置。默认只开「视图」和「崩溃」两个轻量模块，
 * 其余模块（尤其是会旁路请求的网络拦截）需要宿主显式打开。
 */
/** 宿主传入的开关，字段都可选，没填的走默认值。 */
export interface PrismModules {
  view?: boolean;
  data?: boolean;
  file?: boolean;
  crash?: boolean;
  perf?: boolean;
  net?: boolean;
  system?: boolean;
}

/** 解析后的开关，全部是确定的布尔值。 */
export interface ResolvedModules {
  view: boolean;
  data: boolean;
  file: boolean;
  crash: boolean;
  perf: boolean;
  net: boolean;
  system: boolean;
}

/** init 的第三个参数。 */
export interface PrismOptions {
  mountOnStart?: boolean;
  modules?: PrismModules;
}

/** 默认值：视图与崩溃开启，数据 / 文件 / 性能 / 网络 / 系统关闭。 */
const DEFAULT_MODULES: ResolvedModules = {
  view: true,
  data: false,
  file: false,
  crash: true,
  perf: false,
  net: false,
  system: false
};

export class PrismConfig {
  // true 表示 init 时就挂悬浮球；false 表示由宿主决定何时 show()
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

  /**
     * 把宿主传入的选项合并进当前配置，没传的字段保持默认值。
     */
  static apply(options?: PrismOptions): void {
    if (options === undefined) {
      return;
    }

    if (options.mountOnStart !== undefined) {
      PrismConfig.mountOnStart = options.mountOnStart;
    }

    const custom: PrismModules | undefined = options.modules;
    if (custom !== undefined) {
      PrismConfig.modules = {
        view: custom.view !== undefined ? custom.view : DEFAULT_MODULES.view,
        data: custom.data !== undefined ? custom.data : DEFAULT_MODULES.data,
        file: custom.file !== undefined ? custom.file : DEFAULT_MODULES.file,
        crash: custom.crash !== undefined ? custom.crash : DEFAULT_MODULES.crash,
        perf: custom.perf !== undefined ? custom.perf : DEFAULT_MODULES.perf,
        net: custom.net !== undefined ? custom.net : DEFAULT_MODULES.net,
        system: custom.system !== undefined ? custom.system : DEFAULT_MODULES.system
      };
    }
  }

  /** 恢复默认配置，destroy / disable 时调用。 */
  static reset(): void {
    PrismConfig.mountOnStart = true;
    PrismConfig.modules = {
      view: true,
      data: false,
      file: false,
      crash: true,
      perf: false,
      net: false,
      system: false
    };
  }
}
