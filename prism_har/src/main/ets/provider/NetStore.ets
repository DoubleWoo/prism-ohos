/**
 * 网络记录的内存仓库。上限同时按条数和字符数控制，
 * 防止几条超大响应就把工具自己的内存吃掉。
 */
import { NetRecord, MAX_NET_RECORDS } from '../model/NetRecord';

/** 所有记录累计占用的字符上限，约合 4MB 内存。 */
const MAX_NET_BUFFER_CHARS: number = 2 * 1024 * 1024;

export class NetStore {
  private static records: NetRecord[] = [];
  private static seq: number = 0;
  private static totalChars: number = 0;
  private static listeners: Array<() => void> = [];
  private static notifyScheduled: boolean = false;

  /** 生成记录 id：时间戳 + 自增序号，保证唯一。 */
  static nextId(): string {
    NetStore.seq++;
    return `net_${Date.now()}_${NetStore.seq}`;
  }

  /**
     * 新记录插到最前，然后从尾部开始丢，直到条数和字符数都回到上限内。
     */
  static append(record: NetRecord): void {
    NetStore.records.unshift(record);
    NetStore.totalChars += NetStore.costOf(record);
    while ((NetStore.records.length > MAX_NET_RECORDS || NetStore.totalChars > MAX_NET_BUFFER_CHARS)
      && NetStore.records.length > 0) {
      const dropped: NetRecord | undefined = NetStore.records.pop();
      if (dropped !== undefined) {
        NetStore.totalChars -= NetStore.costOf(dropped);
      }
    }
    NetStore.notify();
  }

  /** 当前记录，新的在前。 */
  static list(): NetRecord[] {
    return NetStore.records;
  }

  static count(): number {
    return NetStore.records.length;
  }

  /** 清空记录，但保留自增序号，避免与旧 id 撞车。 */
  static clear(): void {
    NetStore.records = [];
    NetStore.totalChars = 0;
    NetStore.notify();
  }

  /** 彻底复位，包括序号与监听列表。 */
  static reset(): void {
    NetStore.records = [];
    NetStore.seq = 0;
    NetStore.totalChars = 0;
    NetStore.listeners = [];
    NetStore.notifyScheduled = false;
  }

  static subscribe(listener: () => void): void {
    if (NetStore.listeners.indexOf(listener) >= 0) {
      return;
    }
    NetStore.listeners.push(listener);
  }

  static unsubscribe(listener: () => void): void {
    const idx: number = NetStore.listeners.indexOf(listener);
    if (idx >= 0) {
      NetStore.listeners.splice(idx, 1);
    }
  }

  /** 估算一条记录占用的字符数，用于总量控制。 */
  private static costOf(r: NetRecord): number {
    return r.respPreview.length + r.reqPreview.length + r.respHeaders.length +
      r.reqHeaders.length + r.url.length;
  }

  /**
     * 合并通知：一轮里来多条请求只触发一次刷新，避免列表反复重建。
     */
  private static notify(): void {
    if (NetStore.notifyScheduled) {
      return;
    }
    NetStore.notifyScheduled = true;
    setTimeout(() => {
      NetStore.notifyScheduled = false;
      const snapshot: Array<() => void> = NetStore.listeners.slice(0);
      for (let i = 0; i < snapshot.length; i++) {
        snapshot[i]();
      }
    }, 0);
  }
}
