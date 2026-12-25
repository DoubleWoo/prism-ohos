/**
 * 沙箱文件浏览。只读：列目录、看文件内容，不提供删除和导出。
 * 读取有双重上限（预览 256KB、单文件 10MB），防止大文件把工具自己卡死。
 */
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { FileNode, FileListing, FilePreview, MAX_ENTRIES, MAX_PREVIEW_BYTES, MAX_READ_BYTES } from '../model/FileTree';
import { Logger } from '../utils/Logger';

/** 允许预览的扩展名，不在列表里的按二进制处理，不读内容。 */
const TEXT_EXT: string[] = ['txt', 'log', 'json', 'json5', 'md', 'ets', 'ts', 'js', 'xml', 'yaml', 'yml',
  'csv', 'html', 'css', 'ini', 'conf', 'properties'];

export class FileProvider {
  /**
     * 五个常用沙箱目录作为根节点。preferencesDir 在个别版本上取不到，取不到就跳过。
     */
  static roots(ctx: common.UIAbilityContext | null): FileNode[] {
    const out: FileNode[] = [];
    if (ctx === null) {
      return out;
    }
    out.push(FileProvider.rootNode('应用文件 filesDir', ctx.filesDir));
    out.push(FileProvider.rootNode('缓存 cacheDir', ctx.cacheDir));
    out.push(FileProvider.rootNode('临时 tempDir', ctx.tempDir));
    out.push(FileProvider.rootNode('数据库 databaseDir', ctx.databaseDir));
    try {
      out.push(FileProvider.rootNode('首选项 preferencesDir', ctx.preferencesDir));
    } catch (e) {
    }
    return out;
  }

  private static rootNode(label: string, path: string): FileNode {
    const n: FileNode = {
      name: label,
      path: path,
      isDir: true,
      size: 0,
      sizeText: '',
      mtimeText: ''
    };
    return n;
  }

  /**
     * 列目录。目录在前、文件在后，各自按名字排序；超过上限的部分标记为截断。
     */
  static list(dir: string): FileListing {
    const nodes: FileNode[] = [];
    let truncated: boolean = false;
    let error: string = '';

    let names: string[] = [];
    try {
      names = fileIo.listFileSync(dir);
    } catch (e) {
      Logger.error(`列举目录失败：${dir}`, e);
      const fail: FileListing = { nodes: [], truncated: false, error: '无法读取该目录' };
      return fail;
    }

    if (names.length > MAX_ENTRIES) {
      truncated = true;
      names = names.slice(0, MAX_ENTRIES);
    }

    for (let i = 0; i < names.length; i++) {
      const name: string = names[i];
      const full: string = `${dir}/${name}`;
      let isDir: boolean = false;
      let size: number = 0;
      let mtimeText: string = '';
      try {
        const st: fileIo.Stat = fileIo.statSync(full);
        isDir = st.isDirectory();
        if (!isDir) {
          size = st.size;
          mtimeText = FileProvider.fmtTime(st.mtime);
        }
      } catch (e) {
        continue;
      }
      const node: FileNode = {
        name: name,
        path: full,
        isDir: isDir,
        size: size,
        sizeText: isDir ? '' : FileProvider.human(size),
        mtimeText: mtimeText
      };
      nodes.push(node);
    }

    nodes.sort((a: FileNode, b: FileNode): number => {
      if (a.isDir !== b.isDir) {
        return a.isDir ? -1 : 1;
      }
      return a.name.localeCompare(b.name);
    });

    if (nodes.length === 0 && !truncated) {
      error = '空目录';
    }
    const res: FileListing = { nodes: nodes, truncated: truncated, error: error };
    return res;
  }

  /** 按扩展名判断是否文本文件。 */
  static isTextFile(name: string): boolean {
    const dot: number = name.lastIndexOf('.');
    if (dot < 0 || dot === name.length - 1) {
      return false;
    }
    const ext: string = name.substring(dot + 1).toLowerCase();
    for (let i = 0; i < TEXT_EXT.length; i++) {
      if (TEXT_EXT[i] === ext) {
        return true;
      }
    }
    return false;
  }

  /**
     * 预览文件内容，三道拦截：非文本不读、超过 10MB 不读、正常文件只读前 256KB。
     */
  static preview(path: string, fileName: string): FilePreview {
    if (!FileProvider.isTextFile(fileName)) {
      const r: FilePreview = { path: path, text: '', truncated: false, skipped: false, error: '非文本文件，不提供预览' };
      return r;
    }

    let size: number = 0;
    try {
      size = fileIo.statSync(path).size;
    } catch (e) {
      Logger.error(`stat 失败：${path}`, e);
      const r: FilePreview = { path: path, text: '', truncated: false, skipped: false, error: '文件不存在或不可读' };
      return r;
    }

    if (size > MAX_READ_BYTES) {
      const r: FilePreview = {
        path: path, text: '', truncated: false, skipped: true,
        error: `文件 ${FileProvider.human(size)}，超过 10MB 上限，按设计不读取内容`
      };
      return r;
    }

    const limit: number = size > MAX_PREVIEW_BYTES ? MAX_PREVIEW_BYTES : size;
    try {
      const text: string = fileIo.readTextSync(path, { offset: 0, length: limit });
      const r: FilePreview = {
        path: path,
        text: text,
        truncated: size > MAX_PREVIEW_BYTES,
        skipped: false,
        error: ''
      };
      Logger.info(`预览 ${fileName}：${limit}/${size} 字节`);
      return r;
    } catch (e) {
      Logger.error(`读取失败：${path}`, e);
      const r: FilePreview = { path: path, text: '', truncated: false, skipped: false, error: '读取失败（可能是二进制或编码不支持）' };
      return r;
    }
  }

  /** 取路径最后一段。 */
  static baseName(path: string): string {
    const i: number = path.lastIndexOf('/');
    return i < 0 ? path : path.substring(i + 1);
  }

  /** 字节数转人类可读。 */
  static human(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    return `${(bytes / 1048576).toFixed(2)} MB`;
  }

  /** 秒级时间戳格式化成「月-日 时:分」。 */
  private static fmtTime(sec: number): string {
    if (sec <= 0) {
      return '';
    }
    const d: Date = new Date(sec * 1000);
    const mm: string = FileProvider.pad(d.getMonth() + 1);
    const dd: string = FileProvider.pad(d.getDate());
    const hh: string = FileProvider.pad(d.getHours());
    const mi: string = FileProvider.pad(d.getMinutes());
    return `${mm}-${dd} ${hh}:${mi}`;
  }

  private static pad(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }
}
