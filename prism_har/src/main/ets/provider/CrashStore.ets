/**
 * 崩溃记录的持久化。内存里保留固定条数，改动后异步落盘到 filesDir，
 * 让宿主杀掉进程再启动时还能看到上一次的崩溃。
 */
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { CrashRecord, MAX_CRASH_RECORDS } from '../model/CrashRecord';
import { Logger } from '../utils/Logger';

export class CrashStore {
  // 内存中的记录，新的在前
  private static records: CrashRecord[] = [];
  // 落盘路径，init 之后才有效
  private static filePath: string = '';
  // 是否已经尝试过从磁盘载入
  private static loaded: boolean = false;
  // 是否已有一次落盘在排队
  private static pending: boolean = false;
  // 延迟落盘的定时器 id
  private static flushTimer: number = -1;

  /**
     * 绑定路径并从磁盘载入历史记录。结构不完整（缺 crashType）的旧记录直接丢弃。
     */
  static init(ctx: common.UIAbilityContext | null): void {
    if (ctx === null || CrashStore.loaded) {
      return;
    }
    CrashStore.filePath = `${ctx.filesDir}/prism_crashes.json`;
    CrashStore.loaded = true;
    try {
      if (!fileIo.accessSync(CrashStore.filePath)) {
        return;
      }
      const text: string = fileIo.readTextSync(CrashStore.filePath);
      if (text === '') {
        return;
      }
      const arr: CrashRecord[] = JSON.parse(text) as CrashRecord[];
      if (arr !== null && arr !== undefined && arr.length > 0) {
        const kept: CrashRecord[] = [];
        for (let i = 0; i < arr.length && kept.length < MAX_CRASH_RECORDS; i++) {
          if (arr[i].crashType !== undefined) {
            kept.push(arr[i]);
          }
        }
        CrashStore.records = kept;
        Logger.info(`已载入 ${kept.length} 条历史崩溃记录（丢弃 ${arr.length - kept.length} 条旧结构）`);
      }
    } catch (e) {
      Logger.warn('历史崩溃记录读取失败，已忽略', e);
      CrashStore.records = [];
    }
  }

  /** 当前所有记录。返回内部数组本身，调用方只读。 */
  static list(): CrashRecord[] {
    return CrashStore.records;
  }

  /** 记录条数。 */
  static count(): number {
    return CrashStore.records.length;
  }

  /**
     * 追加一条记录。同 id 的重复事件直接忽略——系统有时会重复投递；
     * 新记录插到最前，超出上限的从尾部丢弃。
     */
  static append(rec: CrashRecord): void {
    for (let i = 0; i < CrashStore.records.length; i++) {
      if (CrashStore.records[i].id === rec.id) {
        return;
      }
    }
    const next: CrashRecord[] = [rec];
    for (let i = 0; i < CrashStore.records.length && next.length < MAX_CRASH_RECORDS; i++) {
      next.push(CrashStore.records[i]);
    }
    CrashStore.records = next;
    CrashStore.scheduleFlush();
  }

  /** 清空记录并落盘。 */
  static clear(): void {
    CrashStore.records = [];
    CrashStore.scheduleFlush();
  }

  /**
     * 把落盘推迟到下一个事件循环，合并同一轮里的多次改动，避免频繁写文件。
     */
  private static scheduleFlush(): void {
    if (CrashStore.pending) {
      return;
    }
    CrashStore.pending = true;
    CrashStore.flushTimer = setTimeout(() => {
      CrashStore.flushTimer = -1;
      CrashStore.pending = false;
      CrashStore.flush();
    }, 0);
  }

  /**
     * 全量覆盖写入。用 TRUNC 打开保证文件内容与内存一致；写失败只记日志，绝不外抛。
     */
  private static flush(): void {
    if (CrashStore.filePath === '') {
      return;
    }
    let file: fileIo.File | null = null;
    try {
      const json: string = JSON.stringify(CrashStore.records);
      file = fileIo.openSync(CrashStore.filePath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, json);
      Logger.info(`崩溃记录已落盘：${CrashStore.records.length} 条`);
    } catch (e) {
      Logger.warn('崩溃记录落盘失败（不影响宿主）', e);
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (e) {
        }
      }
    }
  }

  /** 停定时器、删文件、清状态，用于彻底还原环境。 */
  static reset(): void {
    if (CrashStore.flushTimer >= 0) {
      clearTimeout(CrashStore.flushTimer);
      CrashStore.flushTimer = -1;
    }
    try {
      if (CrashStore.filePath !== '' && fileIo.accessSync(CrashStore.filePath)) {
        fileIo.unlinkSync(CrashStore.filePath);
      }
    } catch (e) {
      Logger.warn('清理崩溃记录文件失败（不影响宿主）', e);
    }
    CrashStore.records = [];
    CrashStore.filePath = '';
    CrashStore.loaded = false;
    CrashStore.pending = false;
  }
}
