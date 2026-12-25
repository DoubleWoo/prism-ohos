/**
 * 网络面板。列表展示请求（状态点、方法、URL、状态码、耗时），点开看详情：
 * 请求头、响应头、请求体、响应体、错误信息。
 */
import { NetRecord, netStatusText } from '../model/NetRecord';
import { NetStore } from '../provider/NetStore';

/**
 * 网络面板。订阅 NetStore，来新记录就刷新列表；刷新时按 id 保住当前查看的详情，
 * 否则新请求插入后，用户正在看的那一条会被挤走。
 */
@Component
export struct NetPanel {
  @State records: NetRecord[] = [];
  @State detailIdx: number = -1;
  private netListener: () => void = (): void => {};

  /** 订阅仓库变化。 */
  aboutToAppear(): void {
    this.reload();
    this.netListener = (): void => {
      this.reload();
    };
    NetStore.subscribe(this.netListener);
  }

  /** 退订，避免面板销毁后仍被回调。 */
  aboutToDisappear(): void {
    NetStore.unsubscribe(this.netListener);
  }

  /**
     * 重新拉取列表，并用 id 重新定位当前详情——列表按时间倒序插入，
     * 下标会变，只有 id 是稳定的。
     */
  private reload(): void {
    const currentId: string = this.detailIdx >= 0 && this.detailIdx < this.records.length
      ? this.records[this.detailIdx].id : '';
    this.records = NetStore.list().slice(0);
    if (currentId !== '') {
      let found: number = -1;
      for (let i = 0; i < this.records.length; i++) {
        if (this.records[i].id === currentId) {
          found = i;
          break;
        }
      }
      this.detailIdx = found;
    }
  }

  private okCount(): number {
    let n: number = 0;
    for (const r of this.records) {
      if (r.error.length === 0) {
        n++;
      }
    }
    return n;
  }

  private failCount(): number {
    return this.records.length - this.okCount();
  }

  /** 平均耗时（毫秒），列表头部的汇总文案用。 */
  private avgCost(): number {
    if (this.records.length === 0) {
      return 0;
    }
    let sum: number = 0;
    for (const r of this.records) {
      sum += r.costMs;
    }
    return Math.round(sum / this.records.length);
  }

  /** 状态色：2xx 绿、3xx 橙、其余和失败都标红。 */
  private statusColor(r: NetRecord): string {
    if (r.error.length > 0) {
      return '#E64545';
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return '#2FA84F';
    }
    if (r.statusCode >= 300 && r.statusCode < 400) {
      return '#E89B2C';
    }
    return '#E64545';
  }

  /** 当前查看的记录。下标失效时返回一条空记录，避免详情页读到 undefined。 */
  private cur(): NetRecord {
    if (this.detailIdx >= 0 && this.detailIdx < this.records.length) {
      return this.records[this.detailIdx];
    }
    return {
      id: '', timeText: '', startedAt: 0, url: '', method: '', statusCode: 0,
      costMs: 0, reqBytes: 0, respBytes: 0, contentType: '', error: '',
      respPreview: '', truncated: false, respHeaders: '', reqHeaders: '', reqPreview: ''
    };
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

  /** 列表视图。空态要说明「零侵入是怎么做的」以及版本限制，否则用户以为没生效。 */
  @Builder
  ListView() {
    Column() {
      Row({ space: 8 }) {
        Text(`${this.records.length} 条 · 成功 ${this.okCount()} · 失败 ${this.failCount()} · 均 ${this.avgCost()}ms`)
          .fontSize(9)
          .fontColor('#666666')
          .layoutWeight(1)
          .maxLines(1)
        Text('清空')
          .fontSize(11)
          .fontColor('#E64545')
          .padding({ left: 6, right: 6, top: 6, bottom: 6 })
          .onClick(() => {
            NetStore.clear();
            this.reload();
          })
        Text('刷新')
          .fontSize(11)
          .fontColor('#4A90D9')
          .padding({ left: 4, right: 6, top: 6, bottom: 6 })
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
          Text('暂无请求记录')
            .fontSize(13)
            .fontColor('#999999')
          Text('本模块零侵入记录：注册系统级 HTTP 拦截器旁路观测，\n宿主与三方 SDK 不改任何调用点。\n\nAPI 24+ 自动捕获；API 12–23 系统无观测点，逐请求明细不监测。')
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
        List({ space: 0 }) {
          ForEach(this.records, (r: NetRecord, idx: number) => {
            ListItem() {
              Row({ space: 6 }) {
                Circle({ width: 6, height: 6 })
                  .fill(this.statusColor(r))
                Text(r.method)
                  .fontSize(9)
                  .fontColor('#666666')
                  .width(38)
                Text(r.url)
                  .fontSize(9)
                  .fontColor('#333333')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(netStatusText(r.statusCode, r.error))
                  .fontSize(9)
                  .fontColor(this.statusColor(r))
                  .width(30)
                  .textAlign(TextAlign.End)
                Text(`${r.costMs}ms`)
                  .fontSize(9)
                  .fontColor('#999999')
                  .width(46)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
              .height(34)
              .padding({ left: 10, right: 10 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.detailIdx = idx;
              })
            }
          }, (r: NetRecord) => r.id)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F2F2F2' })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 详情视图：URL、四个指标格、content-type、错误、请求头、响应头、请求体、响应体。 */
  @Builder
  DetailView() {
    Column() {
      Row({ space: 8 }) {
        Text('← 返回')
          .fontSize(11)
          .fontColor('#4A90D9')
          .padding({ left: 10, right: 8, top: 8, bottom: 8 })
          .onClick(() => {
            this.detailIdx = -1;
          })
        Text(`${this.cur().method} ${this.cur().timeText}`)
          .fontSize(9)
          .fontColor('#999999')
          .layoutWeight(1)
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      Scroll() {
        Column({ space: 8 }) {
          Text(this.cur().url)
            .fontSize(10)
            .fontColor('#333333')
            .width('100%')
            .textAlign(TextAlign.Start)

          Row({ space: 10 }) {
            this.StatusCell()
            this.CostCell()
            this.ReqCell()
            this.RespCell()
          }
          .width('100%')

          if (this.cur().contentType.length > 0) {
            Text(`content-type：${this.cur().contentType}`)
              .fontSize(9)
              .fontColor('#888888')
              .width('100%')
          }

          if (this.cur().error.length > 0) {
            Text(this.cur().error)
              .fontSize(10)
              .fontColor('#E64545')
              .width('100%')
              .padding(8)
              .backgroundColor('#FDEDED')
              .borderRadius(4)
          }

          if (this.cur().reqHeaders.length > 0) {
            this.HeadersSection('请求头', this.cur().reqHeaders)
          } else {
            Text('请求头：该请求未设置自定义请求头')
              .fontSize(9)
              .fontColor('#AAAAAA')
              .width('100%')
          }

          if (this.cur().respHeaders.length > 0) {
            this.HeadersSection('响应头', this.cur().respHeaders)
          }

          if (this.cur().reqPreview.length > 0) {
            this.ReqSection()
          }

          if (this.cur().respPreview.length > 0) {
            this.RespSection()
          } else if (this.cur().respBytes > 0) {
            Text(`响应体是二进制（${this.cur().respBytes} B），Prism 不读取二进制内容`)
              .fontSize(9)
              .fontColor('#AAAAAA')
              .width('100%')
          } else if (this.cur().respBytes < 0) {
            Text('响应体超过 2MB 扫描上限，按设计跳过预览')
              .fontSize(9)
              .fontColor('#AAAAAA')
              .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 16 })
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

  /** 指标格：状态码。 */
  @Builder
  StatusCell() {
    Column({ space: 2 }) {
      Text(netStatusText(this.cur().statusCode, this.cur().error))
        .fontSize(11)
        .fontColor(this.statusColor(this.cur()))
        .maxLines(1)
      Text('状态码')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：耗时。 */
  @Builder
  CostCell() {
    Column({ space: 2 }) {
      Text(`${this.cur().costMs} ms`)
        .fontSize(11)
        .fontColor('#333333')
        .maxLines(1)
      Text('耗时')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：请求体大小，超过扫描上限时显示 >2MB。 */
  @Builder
  ReqCell() {
    Column({ space: 2 }) {
      Text(this.cur().reqBytes < 0 ? '>2MB' : `${this.cur().reqBytes} B`)
        .fontSize(11)
        .fontColor('#333333')
        .maxLines(1)
      Text('请求体')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：响应体大小，超过扫描上限时显示 >2MB。 */
  @Builder
  RespCell() {
    Column({ space: 2 }) {
      Text(this.cur().respBytes < 0 ? '>2MB' : `${this.cur().respBytes} B`)
        .fontSize(11)
        .fontColor('#333333')
        .maxLines(1)
      Text('响应体')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 头信息块，请求头与响应头共用。 */
  @Builder
  HeadersSection(label: string, text: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(9)
        .fontColor('#888888')
        .width('100%')
      Text(text)
        .fontSize(9)
        .fontColor('#444444')
        .width('100%')
        .padding(8)
        .backgroundColor('#F7F7F7')
        .borderRadius(4)
        .textAlign(TextAlign.Start)
        .lineHeight(14)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 请求体块。 */
  @Builder
  ReqSection() {
    Column({ space: 4 }) {
      Text('请求体')
        .fontSize(9)
        .fontColor('#888888')
        .width('100%')
      Text(this.cur().reqPreview)
        .fontSize(9)
        .fontColor('#444444')
        .width('100%')
        .padding(8)
        .backgroundColor('#F7F7F7')
        .borderRadius(4)
        .textAlign(TextAlign.Start)
        .lineHeight(14)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 响应体块。内容被截断时在标题旁标注。 */
  @Builder
  RespSection() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text('响应体')
          .fontSize(9)
          .fontColor('#888888')
        if (this.cur().truncated) {
          Text('已截断（上限 256KB）')
            .fontSize(8)
            .fontColor('#E64545')
        }
      }
      .width('100%')

      Text(this.cur().respPreview)
        .fontSize(9)
        .fontColor('#444444')
        .width('100%')
        .padding(8)
        .backgroundColor('#F7F7F7')
        .borderRadius(4)
        .textAlign(TextAlign.Start)
        .lineHeight(14)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
