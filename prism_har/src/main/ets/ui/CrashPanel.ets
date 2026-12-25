/**
 * 崩溃面板。列表展示崩溃与卡死记录，点开看详情：堆栈、线程、前台状态、原始日志路径。
 */
import { CrashRecord } from '../model/CrashRecord';
import { CrashStore } from '../provider/CrashStore';

/**
 * 崩溃面板。列表与详情靠 detailIdx 切换，-1 表示停在列表页。
 */
@Component
export struct CrashPanel {
  // 当前查看的记录下标，-1 表示在列表页
  @State records: CrashRecord[] = [];
  @State detailIdx: number = -1;

  aboutToAppear(): void {
    this.reload();
  }

  /** 从仓库取一份副本。必须换新引用，@State 才会触发刷新。 */
  private reload(): void {
    this.records = CrashStore.list().slice(0);
  }

  build() {
    Column() {
      if (this.detailIdx >= 0 && this.detailIdx < this.records.length) {
        this.DetailView()
      } else {
        this.ListView()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 列表视图。空态要给一句「怎样才能看到崩溃」的引导，否则用户以为功能坏了。 */
  @Builder
  ListView() {
    Column() {
      Row({ space: 6 }) {
        Text(`${this.records.length} 条`)
          .fontSize(10)
          .fontColor('#666666')
        Blank()
        Text('清空')
          .fontSize(11)
          .fontColor('#E64545')
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .onClick(() => {
            CrashStore.clear();
            this.reload();
          })
        Text('刷新')
          .fontSize(11)
          .fontColor('#4A90D9')
          .padding({ left: 4, right: 8, top: 6, bottom: 6 })
          .onClick(() => {
            this.reload();
          })
      }
      .width('100%')
      .padding({ left: 10, right: 2, top: 8, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      if (this.records.length === 0) {
        Column({ space: 8 }) {
          Text('暂无崩溃记录')
            .fontSize(13)
            .fontColor('#999999')
          Text('崩溃事件由系统在应用下次启动时投递。\n可先在宿主里制造一次崩溃，重启后回到这里查看。')
            .fontSize(10)
            .fontColor('#CCCCCC')
            .textAlign(TextAlign.Center)
            .lineHeight(16)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 24, right: 24 })
      } else {
        List() {
          ForEach(this.records, (rec: CrashRecord, idx: number) => {
            ListItem() {
              Column({ space: 3 }) {
                Row({ space: 6 }) {
                  Text(this.badge(rec))
                    .fontSize(8)
                    .fontColor(Color.White)
                    .backgroundColor(this.badgeColor(rec))
                    .borderRadius(3)
                    .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                  Text(rec.errorName === '' ? '未捕获异常' : rec.errorName)
                    .fontSize(10)
                    .fontColor('#333333')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(rec.timeText)
                    .fontSize(8)
                    .fontColor('#AAAAAA')
                }
                .width('100%')

                Text(rec.message === '' ? '（无错误信息）' : rec.message)
                  .fontSize(9)
                  .fontColor('#888888')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .textAlign(TextAlign.Start)
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.detailIdx = idx;
              })
            }
          }, (rec: CrashRecord) => rec.id)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 当前查看的记录。下标失效时返回空记录，避免详情页读到 undefined。 */
  private cur(): CrashRecord {
    if (this.detailIdx >= 0 && this.detailIdx < this.records.length) {
      return this.records[this.detailIdx];
    }
    const empty: CrashRecord = {
      id: '', timeSec: 0, timeText: '—', eventName: '', crashType: '', errorName: '',
      message: '', stack: '', threadName: '', foreground: '—', logPath: ''
    };
    return empty;
  }

  /** 分类标签文案。系统给的是英文枚举，这里翻成人话。 */
  private badge(rec: CrashRecord): string {
    const t: string = rec.crashType;
    if (t === undefined || t === null || t === '') {
      return '异常';
    }
    if (t === 'JsError') {
      return 'JS 崩溃';
    }
    if (t === 'CppCrash') {
      return 'Native 崩溃';
    }
    if (t === 'Freeze' || rec.eventName === 'APP_FREEZE') {
      return '卡死';
    }
    if (t === 'MainThreadJank') {
      return '主线程卡顿';
    }
    return t;
  }

  /** 标签底色：native 崩溃最深，卡死用橙色，其余红色。 */
  private badgeColor(rec: CrashRecord): string {
    const t: string = rec.crashType;
    if (t === 'CppCrash') {
      return '#B3241F';
    }
    if (t === 'Freeze' || rec.eventName === 'APP_FREEZE') {
      return '#E89B2C';
    }
    return '#E64545';
  }

  /** 详情视图。字段逐条展示，堆栈放在最后单独一块，可滚动。 */
  @Builder
  DetailView() {
    Column() {
      Row({ space: 6 }) {
        Button('← 返回')
          .type(ButtonType.Normal)
          .height(26)
          .fontSize(10)
          .fontColor('#4A90D9')
          .backgroundColor('#F2F2F2')
          .borderRadius(6)
          .padding({ left: 8, right: 8 })
          .onClick(() => {
            this.detailIdx = -1;
          })
        Text(this.cur().timeText)
          .fontSize(10)
          .fontColor('#666666')
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 8, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      Scroll() {
        Column({ space: 8 }) {
          this.Field('事件', this.cur().eventName)
          this.Field('崩溃分类', this.cur().crashType === '' ? '—' : this.cur().crashType)
          this.Field('错误类型', this.cur().errorName === '' ? '—' : this.cur().errorName)
          this.Field('错误信息', this.cur().message === '' ? '—' : this.cur().message)
          this.Field('线程', this.cur().threadName === '' ? '—' : this.cur().threadName)
          this.Field('前台状态', this.cur().foreground)
          if (this.cur().logPath !== '') {
            this.Field('原始日志', this.cur().logPath)
          }

          Text('堆栈')
            .fontSize(9)
            .fontColor('#AAAAAA')
            .width('100%')
            .textAlign(TextAlign.Start)
          Text(this.cur().stack === '' ? '（系统未提供堆栈）' : this.cur().stack)
            .fontSize(9)
            .fontColor('#444444')
            .lineHeight(14)
            .width('100%')
            .textAlign(TextAlign.Start)
            .padding(8)
            .backgroundColor('#F7F7F7')
            .borderRadius(4)
        }
        .width('100%')
        .padding(10)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
  }

  /** 一行「标签 + 值」。 */
  @Builder
  Field(label: string, value: string) {
    Column({ space: 2 }) {
      Text(label)
        .fontSize(9)
        .fontColor('#AAAAAA')
        .width('100%')
        .textAlign(TextAlign.Start)
      Text(value)
        .fontSize(11)
        .fontColor('#333333')
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
