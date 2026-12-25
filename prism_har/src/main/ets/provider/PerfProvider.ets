/**
 * 性能采集。两条链路：
 * 帧率靠 UIContext.postFrameCallback 逐帧取时间戳，只读不改帧率策略；
 * 内存靠 hidebug 取值，CPU 靠 /proc/self/stat 的 tick 差分算瞬时占用。
 * 全部按需触发——点一次「抓内存快照」采一次，不在后台常驻任何定时器。
 */
import { FrameCallback } from '@kit.ArkUI';
import { hidebug } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import {
  PerfSnapshot, FRAME_WINDOW, HITCH_FACTOR, DEFAULT_FRAME_BUDGET_MS,
  IDLE_GAP_MS, MODE_BUCKET_MS, SERIES_MAX
} from '../model/PerfStats';
import { PrismState } from '../core/PrismState';
import { PrismPanelState } from '../core/PrismPanelState';
import { Logger } from '../utils/Logger';

// 纳秒转毫秒
const NS_PER_MS: number = 1000000;
// hidebug 返回的单位是 KB，换算成 MB 用
const KB_PER_MB: number = 1024;
// 帧间隔样本少于 10 个时估不出基准帧长，直接用默认值
const MIN_SAMPLES_FOR_BASE: number = 10;
// 恢复统计后 300ms 内不采帧，躲开面板收起动画造成的抖动
const RESUME_SKIP_MS: number = 300;
// /proc/self/stat 的 tick 频率，Linux 用户态固定按 100Hz 计，即一 tick 10ms
const TICK_MS: number = 10;
// 两次 CPU 采样的最小间隔，短于此间隔的差分误差太大，直接沿用上一次的值
const MIN_CPU_SPAN_MS: number = 200;

/**
 * 帧回调。每帧记录时间戳后再把自己续帖一次，形成持续的监听链。
 */
class PrismFrameCallback extends FrameCallback {
  onFrame(frameTimeInNano: number): void {
    PerfProvider.onFrame(frameTimeInNano / NS_PER_MS);
    PerfProvider.repost();
  }
}

export class PerfProvider {
  /** 状态版本号，界面据此判断要不要刷新。 */
  static getVersion(): number {
    return PerfProvider.version;
  }

  /** 状态有变化就自增，作为界面刷新的触发信号。 */
  private static bump(): void {
    PerfProvider.version++;
  }

  /**
     * 面板开关的监听。面板展开时 UI 线程本来就忙，此时采到的帧数据是噪声，
     * 所以展开即暂停统计，收起后再恢复。
     */
  private static panelListener: () => void = (): void => {
    PerfProvider.setUiPaused(PrismPanelState.isOpen());
  };

  /**
     * 设置暂停标志。从暂停恢复时要丢掉紧邻的几帧，否则会把暂停期间的空白
     * 算成一次超长帧。
     */
  static setUiPaused(paused: boolean): void {
    if (PerfProvider.uiPaused === paused) {
      return;
    }
    PerfProvider.uiPaused = paused;
    if (!paused) {
      PerfProvider.discardNextDelta = true;
      PerfProvider.discardUntilTs = 0;
    }
    PerfProvider.bump();
  }

  static isUiPaused(): boolean {
    return PerfProvider.uiPaused;
  }

  /**
     * 每帧回调：记录时间戳并维护滑动窗口。
     * 间隔超过 IDLE_GAP_MS 视为界面静止（没有新帧），单独计为一次长阻塞，
     * 不计入帧间隔统计，否则会把「用户没操作」误判成卡死。
     */
  static onFrame(tsMs: number): void {
    if (!PerfProvider.running) {
      return;
    }
    if (PerfProvider.uiPaused) {
      return;
    }
    if (PerfProvider.frames.length === 0) {
      Logger.info(`帧回调链已打通，首帧时间戳 ${Math.round(tsMs)}ms`);
    }
    if (PerfProvider.discardNextDelta) {
      PerfProvider.discardNextDelta = false;
      PerfProvider.discardUntilTs = tsMs + RESUME_SKIP_MS;
      if (PerfProvider.frames.length > 0) {
        PerfProvider.frames[PerfProvider.frames.length - 1] = tsMs;
      } else {
        PerfProvider.frames.push(tsMs);
      }
      PerfProvider.bump();
      return;
    }
    if (tsMs < PerfProvider.discardUntilTs) {
      return;
    }
    if (PerfProvider.frames.length > 0) {
      const gap: number = tsMs - PerfProvider.frames[PerfProvider.frames.length - 1];
      if (gap >= IDLE_GAP_MS) {
        PerfProvider.longPauseCount++;
        PerfProvider.longPauseMs += gap;
      }
    }
    PerfProvider.frames.push(tsMs);
    if (PerfProvider.frames.length > FRAME_WINDOW) {
      PerfProvider.frames.shift();
    }
    PerfProvider.bump();
  }

  /** 把帧回调重新投递一次以维持监听链。投递失败说明窗口已销毁，直接自停。 */
  static repost(): void {
    if (!PerfProvider.running || PerfProvider.frameCb === null) {
      return;
    }
    try {
      const ui = PrismState.uiContext;
      if (ui !== null) {
        ui.postFrameCallback(PerfProvider.frameCb);
      } else {
        PerfProvider.frameCb = null;
        PerfProvider.running = false;
      }
    } catch (e) {
      Logger.warn('帧回调续帖失败，采样停止', e);
      PerfProvider.frameCb = null;
      PerfProvider.running = false;
    }
  }

  private static running: boolean = false;
  private static frameCb: PrismFrameCallback | null = null;

  private static frames: number[] = [];

  private static uiPaused: boolean = false;
  private static discardNextDelta: boolean = false;
  private static discardUntilTs: number = 0;

  private static version: number = 0;

  private static pssMb: number = 0;
  private static privateDirtyMb: number = 0;
  private static gpuMb: number = 0;
  private static cpuPercent: number = -1;
  private static snapCostMs: number = 0;
  private static snapTime: string = '';

  private static memSeries: number[] = [];
  private static cpuSeries: number[] = [];
  private static longPauseCount: number = 0;
  private static longPauseMs: number = 0;

  private static prevCpuTicks: number = -1;
  private static prevCpuMs: number = 0;
  private static coreCount: number = 0;

  /**
   * 用两次 /proc/self/stat 的 tick 差算瞬时 CPU 占用：
   * Δtick × 10ms 是本区间消耗的 CPU 时间，除以墙钟间隔再乘 100 即百分比。
   * 间隔太短或读数失败时返回 -1，界面显示为「—」。
   */
  private static diffCpu(ticks: number, nowMs: number): number {
    if (ticks < 0) {
      return -1;
    }
    const prevTicks: number = PerfProvider.prevCpuTicks;
    const prevMs: number = PerfProvider.prevCpuMs;
    PerfProvider.prevCpuTicks = ticks;
    PerfProvider.prevCpuMs = nowMs;
    if (prevTicks < 0 || prevMs <= 0) {
      return -1;
    }
    const span: number = nowMs - prevMs;
    if (span < MIN_CPU_SPAN_MS) {
      return -1;
    }
    const usedMs: number = (ticks - prevTicks) * TICK_MS;
    const percent: number = usedMs / span * 100;
    return Math.round(percent * 10) / 10;
  }

  /** 读不到 /proc 时退回 hidebug 的累计平均，只作兜底，数值会明显偏钝。 */
  private static fallbackCpu(): number {
    try {
      const v: number = hidebug.getCpuUsage();
      if (!isFinite(v) || v < 0) {
        return -1;
      }
      return Math.round(v * 1000) / 10;
    } catch (e) {
      return -1;
    }
  }

  /**
   * 预埋一次 CPU tick 基线。差分需要上一拍才能算，面板一打开就记一个，
   * 这样用户第一次点「抓内存快照」就能看到数，而不是一个「—」。
   * 只读一个几百字节的虚拟文件，不开定时器。
   */
  static warmupCpu(): void {
    const ticks: number = PerfProvider.readCpuTicks();
    if (ticks < 0) {
      return;
    }
    PerfProvider.prevCpuTicks = ticks;
    PerfProvider.prevCpuMs = Date.now();
  }

  /**
   * 设备核数。CPU 占用按「单核满载 = 100%」计，多线程并行会超过 100%，
   * 想知道占整机多少就得除以核数，所以这里要拿一个核数出来。
   * 先数 /proc/cpuinfo 的 processor 行，读不到再退到 sysfs 的 present 位图，都没有按 1 处理。
   */
  static cores(): number {
    if (PerfProvider.coreCount > 0) {
      return PerfProvider.coreCount;
    }
    let count: number = PerfProvider.countFromCpuinfo();
    if (count <= 0) {
      count = PerfProvider.countFromSysfs();
    }
    PerfProvider.coreCount = count > 0 ? count : 1;
    Logger.info(`设备核数 ${PerfProvider.coreCount}`);
    return PerfProvider.coreCount;
  }

  /** 数 /proc/cpuinfo 里 processor 开头的行。 */
  private static countFromCpuinfo(): number {
    const text: string = PerfProvider.readSmallFile('/proc/cpuinfo', 16384);
    if (text.length === 0) {
      return 0;
    }
    let count: number = 0;
    const lines: string[] = text.split('\n');
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].indexOf('processor') === 0) {
        count++;
      }
    }
    return count;
  }

  /** 解析 /sys/devices/system/cpu/present 的位图，形如 "0-7" 或 "0-3,5"。 */
  private static countFromSysfs(): number {
    const text: string = PerfProvider.readSmallFile('/sys/devices/system/cpu/present', 256).trim();
    if (text.length === 0) {
      return 0;
    }
    let count: number = 0;
    const segments: string[] = text.split(',');
    for (let i = 0; i < segments.length; i++) {
      const seg: string = segments[i].trim();
      const dash: number = seg.indexOf('-');
      if (dash > 0) {
        const from: number = parseInt(seg.substring(0, dash), 10);
        const to: number = parseInt(seg.substring(dash + 1), 10);
        if (!isNaN(from) && !isNaN(to) && to >= from) {
          count += to - from + 1;
        }
      } else if (seg.length > 0 && !isNaN(parseInt(seg, 10))) {
        count++;
      }
    }
    return count;
  }

  /** 读一个虚拟文件的前若干字节，失败返回空串。 */
  private static readSmallFile(path: string, cap: number): string {
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buf: ArrayBuffer = new ArrayBuffer(cap);
      const len: number = fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      file = null;
      if (len <= 0) {
        return '';
      }
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buf, 0, len));
    } catch (e) {
      Logger.warn(`读 ${path} 失败`, e);
      return '';
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (e) {
          Logger.warn(`关闭 ${path} 失败`, e);
        }
      }
    }
  }

  /** 主线程读一次 /proc/self/stat 的 CPU tick 累计值，读不到返回 -1。 */
  private static readCpuTicks(): number {
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync('/proc/self/stat', fileIo.OpenMode.READ_ONLY);
      const buf: ArrayBuffer = new ArrayBuffer(2048);
      const len: number = fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      file = null;
      if (len <= 0) {
        Logger.warn('读 /proc/self/stat 返回 0 字节');
        return -1;
      }
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(new Uint8Array(buf, 0, len));
      const cut: number = text.lastIndexOf(')');
      if (cut <= 0) {
        Logger.warn('/proc/self/stat 内容异常');
        return -1;
      }
      const parts: string[] = text.substring(cut + 2).split(' ');
      const utime: number = parseInt(parts[11], 10);
      const stime: number = parseInt(parts[12], 10);
      if (isNaN(utime) || isNaN(stime)) {
        Logger.warn('/proc/self/stat CPU 字段解析失败');
        return -1;
      }
      return utime + stime;
    } catch (e) {
      Logger.warn('读 /proc/self/stat 失败', e);
      return -1;
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (e) {
          Logger.warn('关闭 /proc/self/stat 失败', e);
        }
      }
    }
  }

  /** 帧采样是否在跑。 */
  static isRunning(): boolean {
    return PerfProvider.running;
  }

  /** 启动帧采样。必须已有 UIContext，否则直接返回并留日志。 */
  static start(): void {
    if (PerfProvider.running) {
      return;
    }
    if (PrismState.uiContext === null) {
      Logger.warn('UIContext 尚未就绪，帧采样无法启动');
      return;
    }
    PerfProvider.resetWindow();
    PerfProvider.running = true;
    PerfProvider.frameCb = new PrismFrameCallback();
    PerfProvider.repost();
    PrismPanelState.subscribe(PerfProvider.panelListener);
    PerfProvider.setUiPaused(PrismPanelState.isOpen());
    PerfProvider.bump();
    Logger.info('性能采样已启动（FrameCallback，不干预帧率策略）');
  }

  /** 停止帧采样并注销面板监听。 */
  static stop(): void {
    if (!PerfProvider.running) {
      return;
    }
    PerfProvider.frameCb = null;
    PerfProvider.running = false;
    PrismPanelState.unsubscribe(PerfProvider.panelListener);
    PerfProvider.bump();
    Logger.info('性能采样已停止');
  }

  /**
     * 在 UI 线程上采一次内存与 CPU。这是性能面板唯一的手动动作，
     * 采完就把结果连同耗时一起交给界面。
     */
  static sampleOnce(): void {
    const t0: number = Date.now();
    let rawPss: string = '?';
    let rawPrivate: string = '?';
    let rawGpu: string = '?';
    try {
      rawPss = hidebug.getPss().toString();
      rawPrivate = hidebug.getPrivateDirty().toString();
      rawGpu = `${hidebug.getGraphicsMemorySync()}`;
      PerfProvider.pssMb = PerfProvider.kbToMb(BigInt(rawPss));
      PerfProvider.privateDirtyMb = PerfProvider.kbToMb(BigInt(rawPrivate));
      PerfProvider.gpuMb = PerfProvider.kbToMb(BigInt(rawGpu));
    } catch (e) {
      Logger.warn('内存采集失败', e);
    }
    Logger.info(`内存原始值：pss=${rawPss}KB privateDirty=${rawPrivate}KB gpu=${rawGpu}KB`);
    const ticks: number = PerfProvider.readCpuTicks();
    if (ticks < 0) {
      PerfProvider.cpuPercent = PerfProvider.fallbackCpu();
    } else {
      const cpu: number = PerfProvider.diffCpu(ticks, Date.now());
      PerfProvider.cpuPercent = cpu >= 0 ? cpu : PerfProvider.fallbackCpu();
    }
    PerfProvider.snapCostMs = Date.now() - t0;
    PerfProvider.snapTime = PerfProvider.timeText();
    PerfProvider.pushPoint(PerfProvider.pssMb, PerfProvider.cpuPercent);
    PerfProvider.bump();
    Logger.info(`性能快照：TotalPSS ${PerfProvider.pssMb}MB / 独占内存 ${PerfProvider.privateDirtyMb}MB / 显存 ${PerfProvider.gpuMb}MB ` +
      `/ CPU ${PerfProvider.cpuPercent}%，耗时 ${PerfProvider.snapCostMs}ms`);
  }

  /** 追加曲线点，超出上限时只保留最近 SERIES_MAX 个。 */
  private static pushPoint(pssMb: number, cpuPercent: number): void {
    if (pssMb > 0) {
      const next: number[] = PerfProvider.memSeries.concat([pssMb]);
      PerfProvider.memSeries = next.length > SERIES_MAX ? next.slice(next.length - SERIES_MAX) : next;
    }
    if (cpuPercent >= 0) {
      const next: number[] = PerfProvider.cpuSeries.concat([cpuPercent]);
      PerfProvider.cpuSeries = next.length > SERIES_MAX ? next.slice(next.length - SERIES_MAX) : next;
    }
  }

  /** KB 转 MB，保留一位小数。 */
  private static kbToMb(kb: bigint): number {
    const n: number = parseFloat(kb.toString());
    return Math.round(n / KB_PER_MB * 10) / 10;
  }

  /** 当前时刻的 时:分:秒。 */
  private static timeText(): string {
    const d: Date = new Date();
    const p2 = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    return `${p2(d.getHours())}:${p2(d.getMinutes())}:${p2(d.getSeconds())}`;
  }

  /** 清空帧窗口与帧相关累计值，重新开始测帧率时调用；内存读数不在此清理。 */
  private static resetWindow(): void {
    PerfProvider.frames = [];
    PerfProvider.longPauseCount = 0;
    PerfProvider.longPauseMs = 0;
    PerfProvider.bump();
  }

  /**
     * 估算本机基准帧长：取帧间隔的 20 分位，再按 1ms 取整。
     * 不用最小值（易被偶发极短间隔拉低），也不用平均数（会被卡顿拉高），
     * 20 分位在 60Hz 与 120Hz 设备上都能落在真实帧长附近。
     */
  private static baseDelta(deltas: number[]): number {
    if (deltas.length < MIN_SAMPLES_FOR_BASE) {
      return DEFAULT_FRAME_BUDGET_MS;
    }
    const sorted: number[] = deltas.slice().sort((a: number, b: number): number => a - b);
    const idx: number = Math.floor(sorted.length * 0.2);
    const p: number = sorted[Math.min(idx, sorted.length - 1)];
    return Math.max(MODE_BUCKET_MS, Math.round(p / MODE_BUCKET_MS) * MODE_BUCKET_MS);
  }

  /**
     * 按当前滑动窗口算出全部指标。计算只在面板刷新时做，不放在帧回调里。
     * 帧率用「有效帧数 ÷ 有效时长」算，自动跳过界面静止期。
     */
  static snapshot(): PerfSnapshot {
    const n: number = PerfProvider.frames.length;
    let fps: number = 0;
    let windowMs: number = 0;
    let worstMs: number = 0;
    let hitchCount: number = 0;
    let jankRate: number = 0;
    let jankMsPerS: number = 0;
    let droppedFrames: number = 0;
    let maxConsecutiveDropped: number = 0;
    let baseFrameMs: number = DEFAULT_FRAME_BUDGET_MS;
    const longPauseCount: number = PerfProvider.longPauseCount;
    const longPauseMs: number = PerfProvider.longPauseMs;

    if (n >= 2) {
      const deltas: number[] = [];
      let activeMs: number = 0;
      for (let i = 1; i < n; i++) {
        const delta: number = PerfProvider.frames[i] - PerfProvider.frames[i - 1];
        if (delta >= IDLE_GAP_MS) {
          continue;
        }
        deltas.push(delta);
        activeMs += delta;
        if (delta > worstMs) {
          worstMs = delta;
        }
      }

      baseFrameMs = PerfProvider.baseDelta(deltas);
      const thresholdMs: number = baseFrameMs * HITCH_FACTOR;
      const windowS: number = activeMs / 1000;
      let jankMs: number = 0;
      let consecutive: number = 0;

      for (let i = 0; i < deltas.length; i++) {
        const delta: number = deltas[i];
        if (delta > thresholdMs) {
          hitchCount++;
        }
        jankMs += Math.max(0, delta - baseFrameMs);
        const dropped: number = Math.max(0, Math.floor(delta / baseFrameMs) - 1);
        droppedFrames += dropped;
        if (dropped > 0) {
          consecutive += dropped;
          if (consecutive > maxConsecutiveDropped) {
            maxConsecutiveDropped = consecutive;
          }
        } else {
          consecutive = 0;
        }
      }

      if (deltas.length >= 2 && activeMs > 0) {
        const activeFrames: number = deltas.length + 1;
        fps = Math.round(activeFrames * 1000 / activeMs * 10) / 10;
        jankMsPerS = Math.round(jankMs / windowS * 10) / 10;
        jankRate = Math.round(hitchCount * 1000 / activeFrames) / 10;
      }
      windowMs = PerfProvider.frames[n - 1] - PerfProvider.frames[0];
    }

    const snap: PerfSnapshot = {
      running: PerfProvider.running,
      fps: fps,
      frameCount: n,
      worstFrameMs: Math.round(worstMs * 10) / 10,
      hitchCount: hitchCount,
      jankRate: jankRate,
      jankMsPerS: jankMsPerS,
      droppedFrames: droppedFrames,
      maxConsecutiveDropped: maxConsecutiveDropped,
      baseFrameMs: baseFrameMs,
      windowMs: Math.round(windowMs),
      pssMb: PerfProvider.pssMb,
      privateDirtyMb: PerfProvider.privateDirtyMb,
      gpuMb: PerfProvider.gpuMb,
      cpuPercent: PerfProvider.cpuPercent,
      snapCostMs: PerfProvider.snapCostMs,
      snapTime: PerfProvider.snapTime,
      uiPaused: PerfProvider.uiPaused,
      longPauseCount: longPauseCount,
      longPauseMs: Math.round(longPauseMs),
      memSeries: PerfProvider.memSeries,
      cpuSeries: PerfProvider.cpuSeries
    };
    return snap;
  }

  static reset(): void {
    PerfProvider.stop();
    PerfProvider.stop();
    PerfProvider.resetWindow();
    PerfProvider.pssMb = 0;
    PerfProvider.privateDirtyMb = 0;
    PerfProvider.gpuMb = 0;
    PerfProvider.cpuPercent = -1;
    PerfProvider.snapCostMs = 0;
    PerfProvider.snapTime = '';
    PerfProvider.memSeries = [];
    PerfProvider.cpuSeries = [];
    PerfProvider.prevCpuTicks = -1;
    PerfProvider.prevCpuMs = 0;
    PerfProvider.bump();
  }
}
