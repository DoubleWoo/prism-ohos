/**
 * 数据面板。三段：AppStorage 键值、数据库（库 → 表 → 分页数据）、偏好文件（文件 → 键值）。
 * 全部只读。
 */
import { KvEntry, DbFile, TableInfo, TablePage, DataSection, PrefFile } from '../model/DataTree';
import { StorageProvider } from '../provider/StorageProvider';
import { DbProvider } from '../provider/DbProvider';
import { PrefProvider, PrefReadResult } from '../provider/PrefProvider';
import { PrismState } from '../core/PrismState';

// 表数据每页行数
const PAGE_SIZE: number = 12;

/**
 * 数据面板。数据库与偏好都是「列表 → 详情」两级下钻，
 * 靠 dbName / tableName / prefName 是否为空判断当前停在哪一层。
 */
@Component
export struct PrismDataPanel {
  @State section: number = DataSection.AppStorage;
  @State kvs: KvEntry[] = [];
  @State dbs: DbFile[] = [];

  @State dbName: string = '';
  @State tables: TableInfo[] = [];
  @State tableName: string = '';
  @State page: TablePage = { columns: [], rows: [], total: 0, error: '' };
  @State pageOffset: number = 0;
  @State busy: boolean = false;
  @State hint: string = '';

  @State prefs: PrefFile[] = [];
  @State prefName: string = '';
  @State prefKvs: KvEntry[] = [];
  @State prefError: string = '';

  aboutToAppear(): void {
    this.load();
  }

  /** 一次性刷新三段的数据源列表。 */
  private load(): void {
    this.kvs = StorageProvider.collect();
    this.dbs = DbProvider.list(PrismState.context);
    this.prefs = PrefProvider.listFiles(PrismState.context);
  }

  /** 打开偏好文件并读出键值。 */
  private enterPref(f: PrefFile): void {
    const r: PrefReadResult = PrefProvider.read(f.path);
    this.prefKvs = r.entries;
    this.prefError = r.error;
    this.prefName = f.name;
  }

  /** 回到偏好文件列表。 */
  private backFromPref(): void {
    this.prefName = '';
    this.prefKvs = [];
    this.prefError = '';
  }

  /** 打开数据库并读表名。用 busy 挡住重复点击，避免并发开库。 */
  private async enterDb(name: string): Promise<void> {
    const ctx = PrismState.context;
    if (ctx === null || this.busy) {
      return;
    }
    this.busy = true;
    this.hint = '读取表结构…';
    const t0: number = Date.now();
    try {
      this.tables = await DbProvider.loadTables(ctx, name);
      this.dbName = name;
      this.tableName = '';
      this.hint = '';
      console.info(`[Prism] 表结构读取完成：${name} / ${this.tables.length} 张表 / ${Date.now() - t0}ms`);
    } catch (e) {
      this.hint = '读取表结构失败';
      console.error(`[Prism] 表结构读取异常：${e}`);
    }
    this.busy = false;
  }

  /** 打开一张表：重置到第一页再查。 */
  private async enterTable(name: string): Promise<void> {
    this.tableName = name;
    this.pageOffset = 0;
    await this.loadPage();
  }

  /** 按当前偏移取一页数据。 */
  private async loadPage(): Promise<void> {
    const ctx = PrismState.context;
    if (ctx === null || this.busy || this.dbName.length === 0 || this.tableName.length === 0) {
      return;
    }
    this.busy = true;
    this.hint = '查询中…';
    const t0: number = Date.now();
    try {
      this.page = await DbProvider.loadPage(ctx, this.dbName, this.tableName, this.pageOffset, PAGE_SIZE);
      this.hint = '';
      console.info(`[Prism] 分页查询完成：${this.tableName} offset=${this.pageOffset} / ` +
        `${this.page.rows.length} 行 / ${Date.now() - t0}ms`);
    } catch (e) {
      this.hint = '查询失败';
      console.error(`[Prism] 分页查询异常：${e}`);
    }
    this.busy = false;
  }

  /** 回到表列表，顺带清空分页数据。 */
  private backFromTable(): void {
    this.tableName = '';
    this.page = { columns: [], rows: [], total: 0, error: '' };
    this.hint = '';
  }

  /**
     * 总页数。拿不到精确行数（total <= 0）时按「本页是否已满」估算，
     * 此时最多算 2 页，避免翻到一张并不存在的空页。
     */
  private pageCount(): number {
    if (this.page.total <= 0) {
      return this.page.rows.length >= PAGE_SIZE ? 2 : 1;
    }
    return Math.max(1, Math.ceil(this.page.total / PAGE_SIZE));
  }

  private pageIndex(): number {
    return Math.floor(this.pageOffset / PAGE_SIZE) + 1;
  }

  private canPrev(): boolean {
    return this.pageOffset > 0;
  }

  /** 还有没有下一页。行数未知时用「本页是否满 12 行」判断。 */
  private canNext(): boolean {
    if (this.page.total > 0) {
      return this.pageOffset + PAGE_SIZE < this.page.total;
    }
    return this.page.rows.length >= PAGE_SIZE;
  }

  /** 行数文案。统计被 10000 上限截断时显示 10000+ 行。 */
  private totalText(): string {
    if (this.page.total > 10000) {
      return '10000+ 行';
    }
    if (this.page.total <= 0) {
      return '行数未知';
    }
    return `共 ${this.page.total} 行`;
  }

  private backFromDb(): void {
    this.dbName = '';
    this.tables = [];
    this.backFromTable();
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        this.Chip('AppStorage', DataSection.AppStorage)
        this.Chip('数据库', DataSection.Database)
        this.Chip('偏好', DataSection.Preferences)
        Blank()
        Text('刷新')
          .fontSize(11)
          .fontColor('#4A90D9')
          .padding({ left: 6, right: 8, top: 6, bottom: 6 })
          .onClick(() => {
            this.load();
          })
      }
      .width('100%')
      .padding({ left: 8, right: 4, top: 8, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      if (this.section === DataSection.AppStorage) {
        this.AppStorageList()
      } else if (this.section === DataSection.Database) {
        if (this.tableName.length > 0) {
          this.TableDataView()
        } else if (this.dbName.length > 0) {
          this.TableListView()
        } else {
          this.DbList()
        }
      } else if (this.prefName.length > 0) {
        this.PrefKvList()
      } else {
        this.PrefFileList()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 段切换。切到数据库或偏好时顺手刷新一次列表。 */
  @Builder
  Chip(title: string, idx: number) {
    Text(title)
      .fontSize(11)
      .fontColor(this.section === idx ? '#FFFFFF' : '#666666')
      .backgroundColor(this.section === idx ? '#4A90D9' : '#F2F2F2')
      .borderRadius(11)
      .padding({ left: 11, right: 11, top: 5, bottom: 5 })
      .onClick(() => {
        this.section = idx;
        if (idx !== DataSection.AppStorage) {
          this.load();
        }
      })
  }

  /** AppStorage 键值列表：键名 + 值摘要 + 类型。 */
  @Builder
  AppStorageList() {
    if (this.kvs.length === 0) {
      this.Placeholder('AppStorage 为空', '应用尚未写入任何状态')
    } else {
      List() {
        ForEach(this.kvs, (kv: KvEntry) => {
          ListItem() {
            Row() {
              Column({ space: 2 }) {
                Text(kv.key)
                  .fontSize(11)
                  .fontColor('#333333')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(kv.preview)
                  .fontSize(9)
                  .fontColor('#999999')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(kv.typeName)
                .fontSize(8)
                .fontColor('#BBBBBB')
                .margin({ left: 6 })
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .alignItems(VerticalAlign.Top)
          }
        }, (kv: KvEntry) => kv.key)
      }
      .width('100%')
      .layoutWeight(1)
      .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
      .scrollBar(BarState.Auto)
    }
  }

  /** 偏好文件列表，底部说明是「只读读盘」。 */
  @Builder
  PrefFileList() {
    Column() {
      if (this.prefs.length === 0) {
        this.Placeholder('未找到 preferences 文件', '宿主还没有写入任何首选项')
      } else {
        List() {
          ForEach(this.prefs, (f: PrefFile) => {
            ListItem() {
              Row() {
                Column({ space: 2 }) {
                  Text(f.name)
                    .fontSize(11)
                    .fontColor('#333333')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(f.sizeText)
                    .fontSize(9)
                    .fontColor('#999999')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text('›')
                  .fontSize(13)
                  .fontColor('#CCCCCC')
                  .margin({ left: 6 })
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 9, bottom: 9 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.enterPref(f);
              })
            }
          }, (f: PrefFile) => f.name)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)
      }

      Text('点文件名查看键值（只读，直接读磁盘上的 XML，不碰 preferences 实例）')
        .fontSize(9)
        .fontColor('#CCCCCC')
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 偏好文件的键值列表。解析出错时在底部用橙色提示，列表本身照常显示。 */
  @Builder
  PrefKvList() {
    Column() {
      Row({ space: 6 }) {
        Text('← 偏好列表')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ top: 6, bottom: 6, right: 8 })
          .onClick(() => {
            this.backFromPref();
          })
        Text(this.prefName)
          .fontSize(9)
          .fontColor('#999999')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${this.prefKvs.length} 条`)
          .fontSize(9)
          .fontColor('#666666')
      }
      .width('100%')
      .padding({ left: 10, right: 10 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#F7F7F7')

      if (this.prefKvs.length === 0) {
        this.Placeholder('没有可读的键值',
          this.prefError.length > 0 ? this.prefError : '这个 preferences 文件里还没有任何 key')
      } else {
        List() {
          ForEach(this.prefKvs, (kv: KvEntry) => {
            ListItem() {
              Row() {
                Column({ space: 2 }) {
                  Text(kv.key)
                    .fontSize(11)
                    .fontColor('#333333')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(kv.preview)
                    .fontSize(9)
                    .fontColor('#999999')
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text(kv.typeName)
                  .fontSize(8)
                  .fontColor('#BBBBBB')
                  .margin({ left: 6 })
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 7, bottom: 7 })
              .alignItems(VerticalAlign.Top)
            }
          }, (kv: KvEntry) => kv.key)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)

        if (this.prefError.length > 0) {
          Text(this.prefError)
            .fontSize(9)
            .fontColor('#C98A00')
            .width('100%')
            .padding({ left: 10, right: 10, top: 6, bottom: 8 })
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 数据库文件列表。 */
  @Builder
  DbList() {
    Column() {
      if (this.dbs.length === 0) {
        this.Placeholder('未找到 .db 文件', '沙箱 databaseDir/rdb 下暂无数据库')
      } else {
        List() {
          ForEach(this.dbs, (db: DbFile) => {
            ListItem() {
              Row() {
                Text(db.name)
                  .fontSize(11)
                  .fontColor('#333333')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(db.sizeText)
                  .fontSize(9)
                  .fontColor('#999999')
                Text('›')
                  .fontSize(13)
                  .fontColor('#CCCCCC')
                  .margin({ left: 6 })
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 9, bottom: 9 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.enterDb(db.name);
              })
            }
          }, (db: DbFile) => db.name)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)
      }

      Text(this.hint.length > 0 ? this.hint : '点库名查看表结构（只读，每次最多 12 行）')
        .fontSize(9)
        .fontColor('#CCCCCC')
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 表名列表。打不开库时提示可能是加密库或加密等级不匹配。 */
  @Builder
  TableListView() {
    Column() {
      Row({ space: 6 }) {
        Text('← 库列表')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ top: 6, bottom: 6, right: 8 })
          .onClick(() => {
            this.backFromDb();
          })
        Text(this.dbName)
          .fontSize(9)
          .fontColor('#999999')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${this.tables.length} 张表`)
          .fontSize(9)
          .fontColor('#666666')
      }
      .width('100%')
      .padding({ left: 10, right: 10 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#F7F7F7')

      if (this.busy) {
        this.Placeholder('读取中…', '')
      } else if (this.tables.length === 0) {
        this.Placeholder('没有可读的表', '可能是加密库，或 securityLevel 不匹配')
      } else {
        List() {
          ForEach(this.tables, (t: TableInfo) => {
            ListItem() {
              Row() {
                Text(t.name)
                  .fontSize(11)
                  .fontColor('#333333')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('›')
                  .fontSize(13)
                  .fontColor('#CCCCCC')
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.enterTable(t.name);
              })
            }
          }, (t: TableInfo) => t.name)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  /**
     * 表数据视图。横向可滚动的表格，列宽固定 88vp，隔行浅灰底；
     * 顶部翻页，底部显示页码、总行数与截断说明。
     */
  @Builder
  TableDataView() {
    Column() {
      Row({ space: 6 }) {
        Text('← 表')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ top: 6, bottom: 6, right: 8 })
          .onClick(() => {
            this.backFromTable();
          })
        Text(`${this.dbName} · ${this.tableName}`)
          .fontSize(9)
          .fontColor('#999999')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('上一页')
          .fontSize(10)
          .fontColor(this.canPrev() ? '#4A90D9' : '#CCCCCC')
          .padding({ left: 4, right: 4, top: 6, bottom: 6 })
          .onClick(() => {
            if (this.canPrev()) {
              this.pageOffset = Math.max(0, this.pageOffset - PAGE_SIZE);
              this.loadPage();
            }
          })
        Text('下一页')
          .fontSize(10)
          .fontColor(this.canNext() ? '#4A90D9' : '#CCCCCC')
          .padding({ left: 4, right: 4, top: 6, bottom: 6 })
          .onClick(() => {
            if (this.canNext()) {
              this.pageOffset += PAGE_SIZE;
              this.loadPage();
            }
          })
      }
      .width('100%')
      .padding({ left: 10, right: 10 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#F7F7F7')

      if (this.busy) {
        this.Placeholder('查询中…', '')
      } else if (this.page.error.length > 0) {
        this.Placeholder('查询失败', this.page.error)
      } else if (this.page.columns.length === 0) {
        this.Placeholder('这张表是空的', '')
      } else {
        Scroll() {
          Column() {
            Row() {
              ForEach(this.page.columns, (c: string) => {
                Text(c)
                  .fontSize(8)
                  .fontColor('#FFFFFF')
                  .backgroundColor('#8E8E8E')
                  .width(88)
                  .padding({ left: 4, right: 4, top: 5, bottom: 5 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }, (c: string) => c)
            }

            ForEach(this.page.rows, (r: string[], ri: number) => {
              Row() {
                ForEach(this.page.columns, (c: string, ci: number) => {
                  Text(r[ci] !== undefined ? r[ci] : '')
                    .fontSize(8)
                    .fontColor('#333333')
                    .width(88)
                    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .backgroundColor(ri % 2 === 0 ? '#FFFFFF' : '#FAFAFA')
                }, (c: string) => `${ri}_${c}`)
              }
            }, (r: string[], ri: number) => `row_${this.pageOffset}_${ri}`)
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Auto)
        .align(Alignment.TopStart)

        Text(`第 ${Math.floor(this.pageOffset / PAGE_SIZE) + 1}/${this.pageCount()} 页 · ` +
          `${this.totalText()} · 单格超 60 字已截断`)
          .fontSize(9)
          .fontColor('#CCCCCC')
          .width('100%')
          .padding({ left: 10, right: 10, top: 4, bottom: 8 })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 居中占位：主标题 + 可选说明。 */
  @Builder
  Placeholder(title: string, hint: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(13)
        .fontColor('#999999')
      if (hint !== '') {
        Text(hint)
          .fontSize(10)
          .fontColor('#CCCCCC')
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 20, right: 20 })
  }
}
