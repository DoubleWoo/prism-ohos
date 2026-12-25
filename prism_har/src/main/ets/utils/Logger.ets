/**
 * 统一日志出口。所有输出都带 [Prism] 前缀，方便在 hilog 里按 Prism 过滤。
 */
const TAG: string = '[Prism]';

/**
 * 日志门面。分 info / warn / error 三档，与 hilog 级别对应。
 */
export class Logger {
  /** 常规流程信息。宿主正常运行时会打印，调用点要克制，避免刷屏。 */
  static info(msg: string): void {
    console.info(`${TAG} ${msg}`);
  }

  /**
     * 可恢复的异常（采集失败、字段缺失等）。
     * 第二个参数用来带原始错误对象，不带时只打印一句说明。
     */
  static warn(msg: string, err?: Object): void {
    if (err === undefined) {
      console.warn(`${TAG} ${msg}`);
    } else {
      console.warn(`${TAG} ${msg}`, err);
    }
  }

  /** 影响功能可用性的错误，必须人工关注。 */
  static error(msg: string, err?: Object): void {
    if (err === undefined) {
      console.error(`${TAG} ${msg}`);
    } else {
      console.error(`${TAG} ${msg}`, err);
    }
  }
}
