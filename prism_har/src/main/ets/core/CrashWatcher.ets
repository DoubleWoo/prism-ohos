/**
 * 崩溃与卡死监听。走 hiAppEvent 的系统事件订阅，不 hook 任何异常入口，
 * 对宿主运行时零侵入。事件到达后整理成 CrashRecord 存下来供面板查看。
 */
import { hiAppEvent } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { CrashRecord } from '../model/CrashRecord';
import { CrashStore } from '../provider/CrashStore';
import { Logger } from '../utils/Logger';

const WATCHER_NAME: string = 'PrismCrashWatcher';

export class CrashWatcher {
  // 是否已注册监听，避免重复 addWatcher
  private static started: boolean = false;

  /**
     * 注册系统事件监听。只订阅崩溃与卡死两类，其余系统事件一律不接。
     */
  static start(ctx: common.UIAbilityContext): void {
    if (CrashWatcher.started) {
      return;
    }
    CrashStore.init(ctx);

    try {
      hiAppEvent.addWatcher({
        name: WATCHER_NAME,
        appEventFilters: [
          {
            domain: hiAppEvent.domain.OS,
            names: [hiAppEvent.event.APP_CRASH, hiAppEvent.event.APP_FREEZE]
          }
        ],
        onReceive: (domain: string, appEventGroups: Array<hiAppEvent.AppEventGroup>) => {
          CrashWatcher.onEvents(domain, appEventGroups);
        }
      });
      CrashWatcher.started = true;
      Logger.info(`崩溃监听已启动（已有 ${CrashStore.count()} 条历史记录）`);
    } catch (e) {
      Logger.error('崩溃监听启动失败', e);
    }
  }

  /** 事件回调。解析失败只记日志，绝不让异常抛回系统侧。 */
  private static onEvents(domain: string, groups: Array<hiAppEvent.AppEventGroup>): void {
    try {
      for (let g = 0; g < groups.length; g++) {
        const group: hiAppEvent.AppEventGroup = groups[g];
        const infos: Array<hiAppEvent.AppEventInfo> = group.appEventInfos;
        for (let i = 0; i < infos.length; i++) {
          const rec: CrashRecord = CrashWatcher.toRecord(infos[i]);
          CrashStore.append(rec);
          Logger.info(`收到 ${rec.eventName}：${rec.errorName} ${rec.message}`);
        }
      }
    } catch (e) {
      Logger.warn('崩溃事件解析失败', e);
    }
  }

  /**
     * 把系统事件转成面板用的记录。
     * 异常字段优先从 exception 子对象取，取不到再退回事件根字段——
     * 不同系统版本给出的结构并不完全一致。
     */
  private static toRecord(info: hiAppEvent.AppEventInfo): CrashRecord {
    const p: Record<string, Object> = info.params as Record<string, Object>;
    const ex: Record<string, Object> = CrashWatcher.child(p, 'exception');

    let message: string = CrashWatcher.pick(ex, 'message');
    if (message === '') {
      message = CrashWatcher.pick(p, 'error_message');
    }
    // 只保留第一行，多行消息在列表里没法看
    const nl: number = message.indexOf('\n');
    if (nl > 0) {
      message = message.substring(0, nl);
    }

    let stack: string = CrashWatcher.pick(ex, 'stack');
    if (stack === '') {
      stack = CrashWatcher.pick(p, 'stack');
    }

    const rawTime: number = CrashWatcher.num(CrashWatcher.pick(p, 'time'),
      Math.floor(Date.now() / 1000));
    // 系统可能给毫秒也可能给秒，大于 1e11 的按毫秒处理
    const timeSec: number = rawTime > 1e11 ? Math.floor(rawTime / 1000) : rawTime;
    const eventName: string = info.name;
    const crashType: string = CrashWatcher.pick(p, 'crash_type');

    const rec: CrashRecord = {
      id: `${eventName}_${timeSec}_${CrashWatcher.pick(ex, 'name')}`,
      timeSec: timeSec,
      timeText: CrashWatcher.fmtTime(timeSec),
      eventName: eventName,
      crashType: crashType,
      errorName: CrashWatcher.pick(ex, 'name'),
      message: message,
      stack: stack,
      threadName: CrashWatcher.pick(ex, 'thread_name'),
      foreground: CrashWatcher.boolText(p, 'foreground'),
      logPath: CrashWatcher.firstOf(p, 'external_log')
    };
    return rec;
  }

  /** 取子对象，缺失时返回空对象，省掉调用处的判空。 */
  private static child(p: Record<string, Object>, key: string): Record<string, Object> {
    const v: Object = p[key];
    if (v === undefined || v === null) {
      return {} as Record<string, Object>;
    }
    return v as Record<string, Object>;
  }

  /** 取字符串数组的第一个元素，缺失或空数组返回空串。 */
  private static firstOf(p: Record<string, Object>, key: string): string {
    const v: Object = p[key];
    if (v === undefined || v === null) {
      return '';
    }
    const arr: string[] = v as string[];
    if (arr === null || arr === undefined || arr.length === 0) {
      return '';
    }
    return arr[0];
  }

  /** 把前台 / 后台标志转成中文，缺失时显示破折号。 */
  private static boolText(p: Record<string, Object>, key: string): string {
    const v: Object = p[key];
    if (v === undefined || v === null) {
      return '—';
    }
    return v === true ? '前台' : '后台';
  }

  /** 取字段并转成字符串，缺失返回空串。 */
  private static pick(p: Record<string, Object>, key: string): string {
    const v: Object = p[key];
    if (v === undefined || v === null) {
      return '';
    }
    return String(v);
  }

  /** 字符串转数字，转不出来就用默认值。 */
  private static num(s: string, def: number): number {
    if (s === '') {
      return def;
    }
    const n: number = Number(s);
    return isNaN(n) ? def : n;
  }

  /** 秒级时间戳格式化成「月-日 时:分:秒」。 */
  private static fmtTime(sec: number): string {
    if (sec <= 0) {
      return '—';
    }
    const d: Date = new Date(sec * 1000);
    const mm: string = CrashWatcher.pad(d.getMonth() + 1);
    const dd: string = CrashWatcher.pad(d.getDate());
    const hh: string = CrashWatcher.pad(d.getHours());
    const mi: string = CrashWatcher.pad(d.getMinutes());
    const ss: string = CrashWatcher.pad(d.getSeconds());
    return `${mm}-${dd} ${hh}:${mi}:${ss}`;
  }

  /** 补零到两位。 */
  private static pad(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }

  /** 注销监听。没启动过就什么都不做。 */
  static stop(): void {
    if (!CrashWatcher.started) {
      return;
    }
    try {
      hiAppEvent.removeWatcher({ name: WATCHER_NAME });
    } catch (e) {
      Logger.warn('崩溃监听移除失败', e);
    }
    CrashWatcher.started = false;
  }

  /** 停监听并清空已存记录。 */
  static reset(): void {
    CrashWatcher.stop();
    CrashStore.reset();
  }
}
