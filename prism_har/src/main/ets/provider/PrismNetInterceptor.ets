/**
 * 网络拦截入口，两条链路：
 * 1. 系统级只读拦截器（API 24+）：从系统观测点旁路取数据，宿主不用改任何代码；
 * 2. createHttp 包装兜底：低版本或拿不到系统观测点时用，只记录 URL 与 method，不接管请求。
 */
import { http } from '@kit.NetworkKit';
import prismNative, {
  PrismNativeNetEvent,
  PrismNativePatchedEvent,
  PrismNativeRequestRecord,
  PrismPatchProbeResult
} from 'libprism_net.so';
import { PrismConfig } from '../core/PrismConfig';
import { PrismNetCapture } from './PrismNetCapture';
import { Logger } from '../utils/Logger';
import { SafeRun } from '../utils/SafeRun';

/** 拦截器状态，面板上用来解释「为什么没有数据」。 */
export interface PrismInterceptorStatus {
  supported: boolean;
  apiLevel: number;
  active: boolean;
  patched: boolean;
}

/** native 侧约定的成功返回码。 */
const RESULT_OK: number = 0;

export class PrismNetInterceptor {
  private static probed: boolean = false;
  private static supported: boolean = false;
  private static apiLevel: number = 0;
  private static active: boolean = false;
  private static patchActive: boolean = false;
  private static warnedUnsupported: boolean = false;
  private static callbackBound: boolean = false;

  /**
     * 绑定 native 回调，只绑一次。每个回调都包一层 SafeRun，
     * 解析出错也不让异常抛回 native 线程。
     */
  private static bindCallback(): void {
    if (PrismNetInterceptor.callbackBound) {
      return;
    }
    prismNative.setCallback((ev: PrismNativeNetEvent): void => {
      if (ev.kind === 'request') {
        SafeRun.run<boolean>('net.request.record', (): boolean => {
          PrismNetCapture.recordRequest(ev as PrismNativeRequestRecord);
          return true;
        }, false);
        return;
      }
      if (ev.kind === 'patched') {
        PrismNetInterceptor.subscribePatched(ev as PrismNativePatchedEvent);
        return;
      }
      SafeRun.run<boolean>('net.global.record', (): boolean => {
        PrismNetCapture.recordGlobal(ev);
        return true;
      }, false);
    });
    PrismNetInterceptor.callbackBound = true;
  }

  /**
     * 启用拦截。先探测系统能力，再决定走系统观测点还是 createHttp 包装。
     * 整个流程包在 SafeRun 里：拦截器起不来只是没数据，不能影响宿主。
     */
  static start(): void {
    if (!PrismConfig.modules.net) {
      return;
    }
    SafeRun.run<boolean>('net.global.start', (): boolean => {
      if (!PrismNetInterceptor.probed) {
        PrismNetInterceptor.supported = prismNative.isSupported();
        PrismNetInterceptor.apiLevel = prismNative.capability();
        PrismNetInterceptor.probed = true;
        if (PrismNetInterceptor.supported) {
          const reqStageRet: number = prismNative.probeRequestStage();
          Logger.info(`HTTP 只读拦截器 request 阶段探测：ret=${reqStageRet}（0 表示支持）`);
        }
        const patchProbe: PrismPatchProbeResult = prismNative.probePatchHttp();
        Logger.info(`createHttp 包装探测：loadOk=${patchProbe.loadOk} ` +
          `getCreateHttp=${patchProbe.getCreateHttp} setOk=${patchProbe.setOk} ` +
          `verified=${patchProbe.verified}`);
      }
      PrismNetInterceptor.bindCallback();
      if (!PrismNetInterceptor.supported) {
        if (!PrismNetInterceptor.warnedUnsupported) {
          PrismNetInterceptor.warnedUnsupported = true;
          Logger.info('当前系统低于 API 24，无系统级观测点；逐请求明细监测不可用，已放弃（不监测）');
        }
        PrismNetInterceptor.tryPatch();
        return true;
      }
      if (PrismNetInterceptor.active) {
        return true;
      }
      const addRet: number = prismNative.install();
      if (addRet !== RESULT_OK) {
        Logger.warn(`HTTP 全局只读拦截器注册失败：ret=${addRet}`);
        return true;
      }
      PrismNetInterceptor.active = true;
      const startRet: number = prismNative.start();
      if (startRet !== RESULT_OK) {
        Logger.warn(`HTTP 全局只读拦截器启用失败：ret=${startRet}`);
        return true;
      }
      const suffix: string = PrismNetInterceptor.apiLevel >= 26
        ? '，含 request 阶段 URL 观测（API 26+）' : '';
      Logger.info(`零侵入 HTTP 拦截器已启用（API ${PrismNetInterceptor.apiLevel}+）${suffix}`);
      return true;
    }, false);
  }

  /** 尝试启用 createHttp 包装兜底。失败就静默返回，说明系统不接受这种包装。 */
  private static tryPatch(): void {
    if (PrismNetInterceptor.patchActive) {
      return;
    }
    const ret: number = prismNative.patchHttp();
    if (ret !== RESULT_OK) {
      return;
    }
    PrismNetInterceptor.patchActive = true;
    Logger.info('createHttp 包装兜底已启用：@ohos.net.http 流量将带 URL/method 旁路记录');
  }

  /**
     * 处理被包装的请求：等原 promise 落地后再记录结果。
     * promise 必须原样交还宿主，不改变它的状态和返回值。
     */
  private static subscribePatched(ev: PrismNativePatchedEvent): void {
    SafeRun.run<boolean>('net.patch.subscribe', (): boolean => {
      ev.promise.then((resp: object): void => {
        SafeRun.run<boolean>('net.patch.record', (): boolean => {
          PrismNetCapture.recordFromPatch(ev.url, ev.method, ev.startedAtMs,
            ev.reqHeaders, resp as http.HttpResponse);
          return true;
        }, false);
      }).catch((err: Object): void => {
        SafeRun.run<boolean>('net.patch.recordError', (): boolean => {
          PrismNetCapture.recordPatchError(ev.url, ev.method, ev.startedAtMs, ev.reqHeaders, err);
          return true;
        }, false);
      });
      return true;
    }, false);
  }

  /** 停用并还原：先还原包装，再摘掉系统拦截器，最后清空缓存。 */
  static stop(): void {
    SafeRun.run<boolean>('net.global.stop', (): boolean => {
      if (PrismNetInterceptor.patchActive) {
        prismNative.restoreHttp();
        PrismNetInterceptor.patchActive = false;
        Logger.info('createHttp 包装兜底已还原');
      }
      if (PrismNetInterceptor.active) {
        prismNative.stop();
        prismNative.remove();
        PrismNetInterceptor.active = false;
        PrismNetInterceptor.callbackBound = false;
        PrismNetCapture.reset();
        Logger.info('HTTP 全局拦截器已停用并释放');
      }
      return true;
    }, false);
  }

  /** 当前状态快照。 */
  static status(): PrismInterceptorStatus {
    const s: PrismInterceptorStatus = {
      supported: PrismNetInterceptor.supported,
      apiLevel: PrismNetInterceptor.apiLevel,
      active: PrismNetInterceptor.active,
      patched: PrismNetInterceptor.patchActive
    };
    return s;
  }
}
