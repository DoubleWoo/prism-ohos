/**
 * 文件模块的展示模型与读取上限。
 * 上限的作用是防止一次渲染过多节点、或读取超大文件把工具自己卡死。
 */
/** 目录树里的一个节点，目录与文件只差 isDir 一个标志。 */
export interface FileNode {
  name: string;
  path: string;
  isDir: boolean;
  size: number;
  sizeText: string;
  mtimeText: string;
}

/** 一次列目录的结果。truncated 表示条目数被 MAX_ENTRIES 截断。 */
export interface FileListing {
  nodes: FileNode[];
  truncated: boolean;
  error: string;
}

/** 文件预览结果。skipped 表示因二进制或超限而没读内容，error 非空表示读取失败。 */
export interface FilePreview {
  path: string;
  text: string;
  truncated: boolean;
  skipped: boolean;
  error: string;
}

// 预览最多读 256KB，够看配置和日志头部
export const MAX_PREVIEW_BYTES: number = 256 * 1024;
// 超过 10MB 的文件直接不读
export const MAX_READ_BYTES: number = 10 * 1024 * 1024;
// 单次列目录最多返回 300 条
export const MAX_ENTRIES: number = 300;
