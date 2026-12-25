/**
 * 数据模块（AppStorage / 数据库 / 偏好）的展示模型。
 */
/** 键值对的一行。typeName 是运行时类型名，preview 是截断后的值文本。 */
export interface KvEntry {
  key: string;
  typeName: string;
  preview: string;
}

/** 一个数据库文件，对应一个 RdbStore。 */
export interface DbFile {
  name: string;
  sizeText: string;
}

/** 一个偏好文件。path 指向落盘的 XML，用于回读内容。 */
export interface PrefFile {
  name: string;
  sizeText: string;
  path: string;
}

/** 表名。 */
export interface TableInfo {
  name: string;
}

/**
 * 一页表数据：列名 + 二维行数据 + 总行数（用于算总页数）。
 * error 非空表示这次查询失败，界面直接显示错误而不是空表。
 */
export interface TablePage {
  columns: string[];
  rows: string[][];
  total: number;
  error: string;
}

/** 数据 tab 的三个子视图，数值即 tab 索引。 */
export enum DataSection {
  AppStorage = 0,
  Database = 1,
  Preferences = 2
}
