/**
 * 数据库浏览。只用 querySql 发 SELECT，绝不建表、写数据或改结构。
 * 打开库之前先确认文件存在，否则 relationalStore 会顺手创建一个空库污染宿主目录。
 */
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { DbFile, TableInfo, TablePage } from '../model/DataTree';
import { Logger } from '../utils/Logger';

export class DbProvider {
  /** 统计行数最多数到 1 万，超出按 1 万算，防止大表把 COUNT 拖死。 */
  private static readonly COUNT_CAP: number = 10000;
  /** 依次尝试的加密等级。宿主建库时用哪一级，这里事先并不知道。 */
  private static readonly LEVELS: relationalStore.SecurityLevel[] = [
    relationalStore.SecurityLevel.S1,
    relationalStore.SecurityLevel.S2,
    relationalStore.SecurityLevel.S3,
    relationalStore.SecurityLevel.S4
  ];

  /**
     * 扫描 databaseDir/rdb 下的 .db 文件。大小直接 stat 取，不打开库。
     */
  static list(ctx: common.UIAbilityContext | null): DbFile[] {
    const out: DbFile[] = [];
    if (ctx === null) {
      Logger.warn('DbProvider: context 为空，跳过数据库扫描');
      return out;
    }

    const scanDir: string = `${ctx.databaseDir}/rdb`;
    try {
      const names: string[] = fileIo.listFileSync(scanDir);
      for (let i = 0; i < names.length; i++) {
        const n: string = names[i];
        if (!n.endsWith('.db')) {
          continue;
        }
        let size: number = 0;
        try {
          size = fileIo.statSync(`${scanDir}/${n}`).size;
        } catch (e) {
          size = 0;
        }
        out.push({ name: n, sizeText: DbProvider.human(size) });
      }
    } catch (e) {
      Logger.info(`扫描 ${scanDir} 未命中：${JSON.stringify(e)}`);
    }

    if (out.length === 0) {
      Logger.info(`databaseDir/rdb 下未发现 .db：${scanDir}`);
    } else {
      Logger.info(`发现 ${out.length} 个数据库文件`);
    }
    return out;
  }

  private static human(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    return `${(bytes / 1048576).toFixed(2)} MB`;
  }

  /**
     * 打开库。先确认文件存在，再按 S1→S4 逐级尝试，因为 securityLevel 必须与建库时一致。
     * 全部失败返回 null，调用方按「打不开」处理。
     */
  private static async openStore(ctx: common.UIAbilityContext,
    dbName: string): Promise<relationalStore.RdbStore | null> {
    const path: string = `${ctx.databaseDir}/rdb/${dbName}`;
    let exists: boolean = false;
    try {
      exists = fileIo.accessSync(path);
    } catch (e) {
      exists = false;
    }
    if (!exists) {
      Logger.warn(`数据库文件不存在，拒绝打开以避免创建空库：${path}`);
      return null;
    }
    for (let i = 0; i < DbProvider.LEVELS.length; i++) {
      try {
        return await relationalStore.getRdbStore(ctx, {
          name: dbName,
          securityLevel: DbProvider.LEVELS[i]
        });
      } catch (e) {
      }
    }
    Logger.error(`无法打开 ${dbName}：可能是加密库或 securityLevel 均不匹配`);
    return null;
  }

  private static closeRs(rs: relationalStore.ResultSet | null): void {
    if (rs === null) {
      return;
    }
    try {
      rs.close();
    } catch (e) {
    }
  }

  /** 表名里的双引号要成对转义，否则拼出来的 SQL 会被打断。 */
  private static escapeIdent(name: string): string {
    return name.replace(/"/g, '""');
  }

  /** 从 sqlite_master 读表名，过滤掉 sqlite_ 开头的系统表。 */
  static async loadTables(ctx: common.UIAbilityContext, dbName: string): Promise<TableInfo[]> {
    const out: TableInfo[] = [];
    const store: relationalStore.RdbStore | null = await DbProvider.openStore(ctx, dbName);
    if (store === null) {
      return out;
    }
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await store.querySql(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
      const idx: number = rs.getColumnIndex('name');
      if (idx >= 0) {
        while (rs.goToNextRow()) {
          out.push({ name: rs.getString(idx) });
        }
      }
    } catch (e) {
      Logger.error(`读取 ${dbName} 表结构失败（可能是加密库或 securityLevel 不匹配）`, e);
    } finally {
      DbProvider.closeRs(rs);
    }
    return out;
  }

  /**
     * 分页读取一张表。pageSize 限制在 1..100，避免一次拉太多行；
     * 同时用 COUNT 取总行数（封顶 COUNT_CAP），供翻页按钮判断还有没有下一页。
     */
  static async loadPage(ctx: common.UIAbilityContext, dbName: string, table: string,
    offset: number, pageSize: number): Promise<TablePage> {
    const safeOffset: number = offset > 0 ? Math.floor(offset) : 0;
    const safePageSize: number = pageSize > 0 && pageSize <= 100 ? Math.floor(pageSize) : 12;
    const store: relationalStore.RdbStore | null = await DbProvider.openStore(ctx, dbName);
    if (store === null) {
      return { columns: [], rows: [], total: 0, error: '数据库文件不存在或无法打开（未创建空库）' };
    }
    // 表名统一用双引号包起来，兼容中文表名和关键字表名
    const ident: string = `"${DbProvider.escapeIdent(table)}"`;

    let total: number = 0;
    let cnt: relationalStore.ResultSet | null = null;
    try {
      cnt = await store.querySql(
        `SELECT COUNT(*) AS c FROM (SELECT 1 FROM ${ident} LIMIT ${DbProvider.COUNT_CAP + 1})`);
      if (cnt.goToFirstRow()) {
        total = cnt.getLong(cnt.getColumnIndex('c'));
      }
    } catch (e) {
      Logger.warn(`统计 ${table} 行数失败：${JSON.stringify(e)}`);
    } finally {
      DbProvider.closeRs(cnt);
    }

    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await store.querySql(
        `SELECT * FROM ${ident} LIMIT ${safePageSize} OFFSET ${safeOffset}`);
      const columns: string[] = rs.columnNames;
      const rows: string[][] = [];

      while (rs.goToNextRow()) {
        const row: string[] = [];
        for (let i = 0; i < columns.length; i++) {
          const v: relationalStore.ValueType = rs.getValue(i);
          let text: string = 'NULL';
          if (v !== null && v !== undefined) {
            text = `${v}`;
          }
          // 单个单元格超过 60 字符就截断，否则表格会被撑坏
          row.push(text.length > 60 ? text.substring(0, 60) + '…' : text);
        }
        rows.push(row);
      }
      return { columns: columns, rows: rows, total: total, error: '' };
    } catch (e) {
      Logger.error(`查询 ${dbName}.${table} 失败`, e);
      return { columns: [], rows: [], total: 0, error: '查询失败（加密库或权限不足）' };
    } finally {
      DbProvider.closeRs(rs);
    }
  }
}
