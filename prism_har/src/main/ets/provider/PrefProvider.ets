/**
 * 偏好文件（Preferences）读取。直接解析落盘的 XML，不走 getPreferencesSync——
 * 后者会创建文件并持有实例，等于改动了宿主的数据目录。
 */
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { KvEntry, PrefFile } from '../model/DataTree';
import { Logger } from '../utils/Logger';

/** 单个偏好文件最多读 256KB。 */
const MAX_FILE_BYTES: number = 256 * 1024;
/** 单个值最多预览 160 字符。 */
const PREVIEW_MAX: number = 160;
/** 单个文件最多解析 500 条。 */
const MAX_ENTRIES: number = 500;

/** 读取结果。error 非空时界面显示错误，而不是一张空表。 */
export interface PrefReadResult {
  entries: KvEntry[];
  error: string;
}

const EMPTY_RESULT: PrefReadResult = { entries: [], error: '' };

export class PrefProvider {
  /**
     * 列出偏好文件。跳过 .lock 伴生文件和隐藏文件。
     */
  static listFiles(ctx: common.UIAbilityContext | null): PrefFile[] {
    const out: PrefFile[] = [];
    if (ctx === null) {
      return out;
    }
    const dir: string = ctx.preferencesDir;
    let names: string[] = [];
    try {
      names = fileIo.listFileSync(dir);
    } catch (e) {
      Logger.error('preferencesDir 列举失败', e);
      return out;
    }
    for (let i = 0; i < names.length; i++) {
      const n: string = names[i];
      if (n.endsWith('.lock') || n.startsWith('.')) {
        continue;
      }
      const p: string = `${dir}/${n}`;
      let size: number = 0;
      try {
        const st: fileIo.Stat = fileIo.statSync(p);
        if (!st.isFile()) {
          continue;
        }
        size = st.size;
      } catch (e) {
        continue;
      }
      out.push({ name: n, path: p, sizeText: PrefProvider.sizeText(size) });
    }
    out.sort((a: PrefFile, b: PrefFile) => a.name.localeCompare(b.name));
    return out;
  }

  /** 读文件并解析成键值对。 */
  static read(path: string): PrefReadResult {
    let text: string = '';
    try {
      text = fileIo.readTextSync(path, { offset: 0, length: MAX_FILE_BYTES });
    } catch (e) {
      Logger.error('preferences 文件读取失败', e);
      return { entries: [], error: '文件读取失败' };
    }
    if (text.length === 0) {
      return { entries: [], error: '文件为空' };
    }
    return PrefProvider.parse(text);
  }

  /**
     * 用正则逐条匹配 <类型 key="..." value="..."/> 和 <类型 key="...">内容</类型>。
     * 不引入 XML 解析器：偏好文件结构极简单，正则够用且不增加依赖。
     */
  private static parse(text: string): PrefReadResult {
    const entries: KvEntry[] = [];
    let truncated: boolean = false;
    try {
      const re: RegExp = new RegExp(
        '<([a-zA-Z]+)\\s+key="([^"]*)"(?:\\s+value="([^"]*)")?\\s*(?:/>|>([\\s\\S]*?)</\\1>)', 'g');
      let m: RegExpExecArray | null = re.exec(text);
      while (m !== null) {
        if (entries.length >= MAX_ENTRIES) {
          truncated = true;
          break;
        }
        const tag: string = m[1];
        const key: string = PrefProvider.unescape(m[2]);
        const attr: string = m[3] ?? '';
        const inner: string = m[4] ?? '';
        entries.push(PrefProvider.entry(tag, key, attr, inner));
        m = re.exec(text);
      }
    } catch (e) {
      Logger.error('preferences XML 解析失败', e);
      return { entries: [], error: 'XML 解析失败' };
    }
    if (entries.length === 0 && text.indexOf('<preferences') < 0) {
      return { entries: [], error: '不是 preferences 文件' };
    }
    if (truncated) {
      return { entries: entries, error: `超过 ${MAX_ENTRIES} 条，已截断` };
    }
    return { entries: entries, error: '' };
  }

  /**
     * 把一条 XML 元素转成展示用键值。标签名决定类型：
     * string 取内文，double/float/int/long 取 value 属性，bool 判 true/false，set 展开成数组。
     */
  private static entry(tag: string, key: string, attr: string, inner: string): KvEntry {
    let typeName: string = tag;
    let value: string = '';

    if (tag === 'string') {
      typeName = 'string';
      value = `"${PrefProvider.previewOf(PrefProvider.unescape(inner))}"`;
    } else if (tag === 'double' || tag === 'float' || tag === 'int' || tag === 'long') {
      typeName = 'number';
      value = PrefProvider.trimNumber(attr);
    } else if (tag === 'bool' || tag === 'boolean') {
      typeName = 'boolean';
      value = attr === 'true' ? 'true' : 'false';
    } else if (tag === 'set') {
      typeName = 'set';
      const items: string[] = [];
      const re: RegExp = new RegExp('<[a-zA-Z]+>([\\s\\S]*?)</[a-zA-Z]+>', 'g');
      let m: RegExpExecArray | null = re.exec(inner);
      while (m !== null) {
        items.push(PrefProvider.unescape(m[1]));
        m = re.exec(inner);
      }
      value = `[${items.join(', ')}]`;
    } else {
      value = attr !== '' ? attr : PrefProvider.unescape(inner);
    }

    return { key: key, typeName: typeName, preview: PrefProvider.previewOf(value) };
  }

  /**
     * 去掉数字末尾多余的 0：宿主写整数时会落成 "128.000000"，直接显示很难看。
     */
  private static trimNumber(raw: string): string {
    if (raw === '') {
      return '';
    }
    if (raw.indexOf('.') < 0) {
      return raw;
    }
    let s: string = raw;
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) {
      s = s.substring(0, s.length - 1);
    }
    return s === '' ? '0' : s;
  }

  /** XML 实体反转义。amp 必须最后替换，否则会二次解码。 */
  private static unescape(s: string): string {
    return s.replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&apos;/g, '\'')
      .replace(/&amp;/g, '&');
  }

  private static previewOf(s: string): string {
    return s.length > PREVIEW_MAX ? s.substring(0, PREVIEW_MAX) + '…' : s;
  }

  /** 字节数转人类可读的大小。 */
  static sizeText(size: number): string {
    if (size < 1024) {
      return `${size}B`;
    }
    if (size < 1024 * 1024) {
      return `${(size / 1024).toFixed(1)}KB`;
    }
    return `${(size / 1024 / 1024).toFixed(2)}MB`;
  }
}
