/**
 * 性能面板。顶部是两行操作按钮，中间是指标格，底部是内存 / CPU 趋势图和口径说明。
 * 界面不做任何计算，所有指标直接来自 PerfProvider 的快照。
 */
import { PerfSnapshot, HITCH_FACTOR, IDLE_GAP_MS } from '../model/PerfStats';
import { PerfProvider } from '../provider/PerfProvider';
import { SparkLine } from './SparkLine';

/**
 * 性能面板。用 500ms 定时器轮询 Provider 的版本号，只有版本变了才刷新，
 * 避免每半秒对几十个 @State 盲目赋值。
 */
@Component
export struct PerfPanel {
  @State running: boolean = false;
  @State fps: number = 0;
  @State frameCount: number = 0;
  @State worstMs: number = 0;
  @State hitchCount: number = 0;
  @State jankRate: number = 0;
  @State jankMsPerS: number = 0;
  @State droppedFrames: number = 0;
  @State maxConsecutiveDropped: number = 0;
  @State baseFrameMs: number = 0;
  @State windowMs: number = 0;

  @State pss: number = 0;
  @State privateDirtyMb: number = 0;
  @State gpuMb: number = 0;
  @State cpu: number = -1;
  @State snapCost: number = 0;
  @State snapTime: string = '';

  @State uiPaused: boolean = false;
  @State cores: number = 1;
  @State longPauseCount: number = 0;
  @State longPauseMs: number = 0;
  @State memSeries: number[] = [];
  @State cpuSeries: number[] = [];

  // 轮询定时器，-1 表示没在轮询
  private timer: number = -1;
  // 上次看到的 Provider 版本号
  private lastVersion: number = -1;

  /** 面板一出现就开轮询，测帧率期间靠它把每半秒的新数据刷上来。 */
  aboutToAppear(): void {
    PerfProvider.warmupCpu();
    this.cores = PerfProvider.cores();
    this.startTimer();
    this.lastVersion = PerfProvider.getVersion();
    this.refresh();
  }

  /** 停掉轮询。注意不停止采样——采样独立于面板存在。 */
  aboutToDisappear(): void {
    this.stopTimer();
  }

  private startTimer(): void {
    if (this.timer >= 0) {
      return;
    }
    this.timer = setInterval(() => {
      this.tick();
    }, 500);
  }

  /** 版本号没变直接返回，这是整套轮询的省流核心。 */
  private tick(): void {
    const v: number = PerfProvider.getVersion();
    if (v === this.lastVersion) {
      return;
    }
    this.lastVersion = v;
    this.refresh();
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  /**
     * 把快照逐字段搬进 @State。每个字段先比一次再赋值，
     * 值没变就不触发该字段对应的刷新。
     */
  private refresh(): void {
    this.lastVersion = PerfProvider.getVersion();
    const s: PerfSnapshot = PerfProvider.snapshot();
    if (this.running !== s.running) { this.running = s.running; }
    if (this.fps !== s.fps) { this.fps = s.fps; }
    if (this.frameCount !== s.frameCount) { this.frameCount = s.frameCount; }
    if (this.worstMs !== s.worstFrameMs) { this.worstMs = s.worstFrameMs; }
    if (this.hitchCount !== s.hitchCount) { this.hitchCount = s.hitchCount; }
    if (this.jankRate !== s.jankRate) { this.jankRate = s.jankRate; }
    if (this.jankMsPerS !== s.jankMsPerS) { this.jankMsPerS = s.jankMsPerS; }
    if (this.droppedFrames !== s.droppedFrames) { this.droppedFrames = s.droppedFrames; }
    if (this.maxConsecutiveDropped !== s.maxConsecutiveDropped) { this.maxConsecutiveDropped = s.maxConsecutiveDropped; }
    if (this.baseFrameMs !== s.baseFrameMs) { this.baseFrameMs = s.baseFrameMs; }
    if (this.windowMs !== s.windowMs) { this.windowMs = s.windowMs; }

    if (this.pss !== s.pssMb) { this.pss = s.pssMb; }
    if (this.privateDirtyMb !== s.privateDirtyMb) { this.privateDirtyMb = s.privateDirtyMb; }
    if (this.gpuMb !== s.gpuMb) { this.gpuMb = s.gpuMb; }
    if (this.cpu !== s.cpuPercent) { this.cpu = s.cpuPercent; }
    if (this.snapCost !== s.snapCostMs) { this.snapCost = s.snapCostMs; }
    if (this.snapTime !== s.snapTime) { this.snapTime = s.snapTime; }

    if (this.uiPaused !== s.uiPaused) { this.uiPaused = s.uiPaused; }
    if (this.longPauseCount !== s.longPauseCount) { this.longPauseCount = s.longPauseCount; }
    if (this.longPauseMs !== s.longPauseMs) { this.longPauseMs = s.longPauseMs; }
    if (this.memSeries !== s.memSeries) { this.memSeries = s.memSeries; }
    if (this.cpuSeries !== s.cpuSeries) { this.cpuSeries = s.cpuSeries; }
  }

  /** 开始 / 停止帧率采集，并同步轮询开关。 */
  private toggle(): void {
    if (PerfProvider.isRunning()) {
      PerfProvider.stop();
      this.stopTimer();
    } else {
      PerfProvider.start();
      this.startTimer();
    }
    this.refresh();
  }

  /** 状态行：说明当前在采什么、窗口多长；停止时说明上面显示的是上一轮数据。 */
  private statusText(): string {
    if (this.running) {
      return `帧率采集中 · 窗口 ${this.windowMs}ms`;
    }
    return this.frameCount > 0 ? `已停止 · 上面是上一轮 ${this.frameCount} 帧的数据` : '未开始';
  }

  /** 帧率配色：低于 30 红、低于 50 橙、其余绿；未采样时灰。 */
  private fpsColor(): string {
    if (!this.running || this.fps <= 0) {
      return '#BBBBBB';
    }
    if (this.fps < 30) {
      return '#E64545';
    }
    if (this.fps < 50) {
      return '#E89B2C';
    }
    return '#2FA84F';
  }

  /** 卡顿率超过 5% 标红。 */
  private jankColor(): string {
    return this.jankRate > 5 ? '#E64545' : '#333333';
  }

  /** 每秒卡顿时长超过 5ms/s 标红，这是官方滑动场景的红线。 */
  private msPerSColor(): string {
    return this.jankMsPerS > 5 ? '#E64545' : '#333333';
  }

  /** 出现连续丢帧就用橙色提示。 */
  private droppedColor(): string {
    return this.maxConsecutiveDropped > 0 ? '#E89B2C' : '#333333';
  }

  /** 最慢帧超过卡顿阈值标红。 */
  private worstColor(): string {
    return this.worstMs > this.baseFrameMs * HITCH_FACTOR ? '#E64545' : '#333333';
  }

  /** 进程总内存超过 1.5GB 标红，作为粗略预警线。 */
  private pssColor(): string {
    if (this.pss <= 0) {
      return '#BBBBBB';
    }
    return this.pss > 1500 ? '#E64545' : '#333333';
  }

  /**
   * CPU 占用超过「核数 × 80%」标红。单核 100% 的口径下，
   * 多线程应用跑到 200% 只是两个核在并行，不该按单线程的 80% 去报警。
   */
  private cpuColor(): string {
    if (this.cpu < 0) {
      return '#BBBBBB';
    }
    return this.cpu > this.cores * 80 ? '#E64545' : '#333333';
  }

  /** 快照耗时超过 50ms 用橙色，说明采集动作本身偏重。 */
  private costColor(): string {
    return this.snapCost > 50 ? '#E89B2C' : '#333333';
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Button(this.running ? '停止测帧率' : '开始测帧率')
            .type(ButtonType.Normal)
            .height(26)
            .fontSize(10)
            .fontColor(Color.White)
            .backgroundColor(this.running ? '#E64545' : '#4A90D9')
            .borderRadius(6)
            .padding({ left: 10, right: 10 })
            .onClick(() => {
              this.toggle();
            })
          Button('抓内存快照')
            .type(ButtonType.Normal)
            .height(26)
            .fontSize(10)
            .fontColor('#4A90D9')
            .backgroundColor('#EAF2FB')
            .borderRadius(6)
            .padding({ left: 10, right: 10 })
            .onClick(() => {
              PerfProvider.sampleOnce();
              this.refresh();
            })
          Text('')
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 2 })

      Text(this.statusText())
        .fontSize(9)
        .fontColor('#999999')
        .width('100%')
        .padding({ left: 10, right: 10, bottom: 6 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Divider().color('#EEEEEE')

      Scroll() {
        Column({ space: 10 }) {
          Column({ space: 2 }) {
            if (this.running && this.fps > 0) {
              Text(`${this.fps}`)
                .fontSize(34)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.fpsColor())
            } else if (this.fps > 0) {
              Text(`${this.fps}`)
                .fontSize(34)
                .fontWeight(FontWeight.Bold)
                .fontColor('#BBBBBB')
            } else {
              Text('待采样')
                .fontSize(20)
                .fontColor('#CCCCCC')
                .padding({ top: 8, bottom: 6 })
            }
            Text('FPS')
              .fontSize(9)
              .fontColor('#AAAAAA')
            if (this.uiPaused) {
              Text(this.frameCount > 0
                ? '上面是上次关面板期间的数据 · 面板打开期间的帧不计入'
                : '面板打开期间不计入 · 关掉面板操作应用，再回来查看')
                .fontSize(9)
                .fontColor('#E89B2C')
                .padding({ top: 2 })
            }
          }
          .width('100%')
          .padding({ top: 12, bottom: 4 })
          .alignItems(HorizontalAlign.Center)

          Row({ space: 10 }) {
            this.FramesCell()
            this.WorstCell()
            this.JankCell()
          }
          .width('100%')
          .padding({ left: 10, right: 10 })

          Divider().color('#F2F2F2').margin({ left: 10, right: 10 })

          Row({ space: 10 }) {
            this.HitchCell()
            this.DroppedCell()
            this.MaxConsecutiveCell()
          }
          .width('100%')
          .padding({ left: 10, right: 10 })

          if (this.longPauseCount > 0) {
            Text(`另有 ${this.longPauseCount} 段 ≥${IDLE_GAP_MS}ms 的间隔，共 ${Math.round(this.longPauseMs / 100) / 10}s，未计入上方指标`)
              .fontSize(9)
              .fontColor('#E89B2C')
              .width('100%')
              .textAlign(TextAlign.Start)
              .padding({ left: 12, right: 12, top: 2 })
          }

          Divider().color('#F2F2F2').margin({ left: 10, right: 10 })

          Row({ space: 10 }) {
            this.PssCell()
            this.PrivateDirtyCell()
            this.GpuCell()
          }
          .width('100%')
          .padding({ left: 10, right: 10 })

          Row({ space: 10 }) {
            this.CpuCell()
            this.CostCell()
            this.JankMsPerSCell()
          }
          .width('100%')
          .padding({ left: 10, right: 10 })

          Divider().color('#F2F2F2').margin({ left: 10, right: 10 })

          SparkLine({ title: 'PSS 趋势', values: this.memSeries, barColor: '#4A90D9', unit: 'MB' })
          SparkLine({ title: 'CPU 趋势', values: this.cpuSeries, barColor: '#E89B2C', unit: '%' })
          Column({ space: 3 }) {
            Text(this.snapTime.length > 0
              ? `最近一次内存/CPU 于 ${this.snapTime}，快照耗时 ${this.snapCost}ms`
              : '抓一次填一次：内存与 CPU 都由「抓内存快照」在主线程当场取，不在后台常驻任何定时器')
              .fontSize(9)
              .fontColor('#BBBBBB')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text('PSS(含Swap) = 系统统计的进程总占用，含按比例分摊的共享库；独占内存 = 本进程私有的部分（Private Dirty），涨了基本就是自己的问题；显存 = graph + gl')
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text(`CPU 按单核满载 = 100% 计：多线程并行会超过 100%（200% 即两个核在跑本进程）。占整机比例 = 该值 ÷ ${this.cores}（本机核数），超过 ${this.cores * 80}% 标红`)
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text('帧率只统计面板关闭期间：面板本身也要吃宿主的帧预算，把它自己的渲染混进统计，等于让工具给自己记账。内存与 CPU 是点一次取一次，与面板开关无关。')
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text(`卡顿判定：帧间隔 > 基准周期 × ${HITCH_FACTOR}（本次基准 ${this.baseFrameMs > 0 ? this.baseFrameMs : '—'}ms，取窗口内帧间隔 P20 低百分位，自动适配刷新率）；间隔 ≥ ${IDLE_GAP_MS}ms 单独计为长停顿，不进上方指标`)
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text('可变刷新率机型（LTPO）在 120Hz 与 60Hz 之间切换时，基准周期会随实际帧间隔浮动，跨刷新率段的数据仅供参考')
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
            Text(`卡顿率 ms/s 为官方《帧率》标准口径（滑动场景红线 ≤5ms/s），与百分比口径不可互推`)
              .fontSize(9)
              .fontColor('#CCCCCC')
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 4, bottom: 12 })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
  }

  /** 指标格：参与统计的帧数。 */
  @Builder
  FramesCell() {
    Column({ space: 2 }) {
      Text(`${this.frameCount}`)
        .fontSize(14)
        .fontColor('#333333')
      Text('帧数')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：窗口内最慢的一帧。 */
  @Builder
  WorstCell() {
    Column({ space: 2 }) {
      Text(this.worstMs <= 0 ? '—' : `${this.worstMs} ms`)
        .fontSize(14)
        .fontColor(this.worstColor())
      Text('最慢帧')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：卡顿帧占比，百分比口径。 */
  @Builder
  JankCell() {
    Column({ space: 2 }) {
      Text(`${this.jankRate}%`)
        .fontSize(14)
        .fontColor(this.jankColor())
      Text('卡顿率')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：超过卡顿阈值的帧数。 */
  @Builder
  HitchCell() {
    Column({ space: 2 }) {
      Text(`${this.hitchCount}`)
        .fontSize(14)
        .fontColor('#333333')
      Text('卡顿帧')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：按帧预算折算出的掉帧数。 */
  @Builder
  DroppedCell() {
    Column({ space: 2 }) {
      Text(`${this.droppedFrames}`)
        .fontSize(14)
        .fontColor('#333333')
      Text('丢帧数')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：最长连续掉帧次数。 */
  @Builder
  MaxConsecutiveCell() {
    Column({ space: 2 }) {
      Text(`${this.maxConsecutiveDropped}`)
        .fontSize(14)
        .fontColor(this.droppedColor())
      Text('最大连续丢帧')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：每秒卡顿时长，与官方《帧率》标准口径一致。 */
  @Builder
  JankMsPerSCell() {
    Column({ space: 2 }) {
      Text(`${this.jankMsPerS} ms/s`)
        .fontSize(14)
        .fontColor(this.msPerSColor())
      Text('卡顿率(官方)')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：进程总内存 PSS。 */
  @Builder
  PssCell() {
    Column({ space: 2 }) {
      Text(this.pss <= 0 ? '—' : `${this.pss} MB`)
        .fontSize(14)
        .fontColor(this.pssColor())
        .maxLines(1)
      Text('PSS(含Swap)')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：独占内存（Private Dirty），最接近「自己的真实占用」。 */
  @Builder
  PrivateDirtyCell() {
    Column({ space: 2 }) {
      Text(this.privateDirtyMb <= 0 ? '—' : `${this.privateDirtyMb} MB`)
        .fontSize(14)
        .fontColor('#333333')
        .maxLines(1)
      Text('独占内存')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：显存。 */
  @Builder
  GpuCell() {
    Column({ space: 2 }) {
      Text(this.gpuMb <= 0 ? '—' : `${this.gpuMb} MB`)
        .fontSize(14)
        .fontColor('#333333')
        .maxLines(1)
      Text('显存')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：进程 CPU 占用。 */
  @Builder
  CpuCell() {
    Column({ space: 2 }) {
      Text(this.cpu < 0 ? '—' : `${this.cpu}%`)
        .fontSize(14)
        .fontColor(this.cpuColor())
      Text('CPU')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 指标格：取这次快照本身花了多久。 */
  @Builder
  CostCell() {
    Column({ space: 2 }) {
      Text(this.snapCost <= 0 ? '—' : `${this.snapCost} ms`)
        .fontSize(14)
        .fontColor(this.costColor())
      Text('快照耗时')
        .fontSize(8)
        .fontColor('#AAAAAA')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}
