/**
 * 读取宿主 AppStorage 里的键值，只读不改。
 * 值统一压成一行摘要：字符串截断、数组最多展开 3 项、对象最多展开 8 个字段。
 */
import { KvEntry } from '../model/DataTree';
import { Logger } from '../utils/Logger';

/** 工具自身写进 AppStorage 的键，展示时过滤掉。 */
const SELF_KEYS: string[] = ['prism_panel_open'];

/** 单条预览最长 200 字符。 */
const PREVIEW_MAX: number = 200;
/** 对象最多展开 8 个字段。 */
const FIELD_MAX: number = 8;
/** 字符串最多显示 40 字符。 */
const STRING_MAX: number = 40;

export class StorageProvider {
  /** 采集全部键值并按 key 排序，方便查找。 */
  static collect(): KvEntry[] {
    const out: KvEntry[] = [];
    try {
      for (const k of AppStorage.keys()) {
        if (SELF_KEYS.indexOf(k) >= 0) {
          continue;
        }
        out.push(StorageProvider.entry(k));
      }
    } catch (e) {
      Logger.error('AppStorage 采集失败', e);
    }
    out.sort((a: KvEntry, b: KvEntry) => a.key.localeCompare(b.key));
    return out;
  }

  /** 生成一条展示数据。读取异常降级成一句提示，不抛错。 */
  private static entry(key: string): KvEntry {
    let typeName: string = 'undefined';
    let preview: string = '';

    try {
      const v: Object | undefined = AppStorage.get<Object>(key);
      if (v === undefined) {
        typeName = 'undefined';
        preview = 'undefined';
      } else if (v === null) {
        typeName = 'null';
        preview = 'null';
      } else {
        typeName = typeof v;
        preview = StorageProvider.summarize(v, 0);
        if (preview.length > PREVIEW_MAX) {
          preview = preview.substring(0, PREVIEW_MAX) + '…';
        }
      }
    } catch (e) {
      preview = '<读取失败>';
    }

    return { key: key, typeName: typeName, preview: preview };
  }

  /**
     * 把任意值压成一行摘要。depth 控制嵌套层级：第 2 层起只给长度或字段数，
     * 避免循环引用和超深结构把渲染拖垮。
     */
  private static summarize(v: Object, depth: number): string {
    if (v === null) {
      return 'null';
    }
    const t: string = typeof v;
    if (t === 'string') {
      const s: string = v as string;
      return s.length > STRING_MAX ? `"${s.substring(0, STRING_MAX)}…"` : `"${s}"`;
    }
    if (t === 'number' || t === 'boolean') {
      return String(v);
    }
    if (t === 'function') {
      return '<函数>';
    }
    if (t === 'object' && Array.isArray(v)) {
      const arr: Object[] = v as Object[];
      if (depth >= 1) {
        return `[${arr.length} 项]`;
      }
      const parts: string[] = [];
      const n: number = arr.length > 3 ? 3 : arr.length;
      for (let i = 0; i < n; i++) {
        parts.push(StorageProvider.summarize(arr[i], depth + 1));
      }
      if (arr.length > n) {
        parts.push('…');
      }
      return `[${parts.join(', ')}]`;
    }
    if (t === 'object') {
      let keys: string[] = [];
      try {
        keys = Object.keys(v as Object);
      } catch (e) {
        return '{对象}';
      }
      if (depth >= 1) {
        return `{${keys.length} 字段}`;
      }
      const rec: Record<string, Object> = v as Record<string, Object>;
      const parts: string[] = [];
      const n: number = keys.length > FIELD_MAX ? FIELD_MAX : keys.length;
      for (let i = 0; i < n; i++) {
        const k: string = keys[i];
        let field: Object | undefined = undefined;
        try {
          field = rec[k];
        } catch (e) {
          field = undefined;
        }
        if (field === undefined) {
          parts.push(`${k}: undefined`);
        } else {
          parts.push(`${k}: ${StorageProvider.summarize(field, depth + 1)}`);
        }
      }
      if (keys.length > n) {
        parts.push(`… 共 ${keys.length} 字段`);
      }
      return `{${parts.join(', ')}}`;
    }
    return String(v);
  }
}
