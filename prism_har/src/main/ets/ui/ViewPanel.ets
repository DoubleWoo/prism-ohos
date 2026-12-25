/**
 * 视图面板。把组件树摊平成可展开的列表，顶部给出四个体检指标，
 * 支持选中两个节点量间距，也可以进入点选模式或网格模式。
 */
import { display } from '@kit.ArkUI';
import {
  ViewNode,
  ViewResult,
  ViewStats,
  RectBox,
  MAX_CHILDREN,
  MAX_DEPTH,
  MAX_TOTAL_NODES,
  rectWidth,
  rectHeight
} from '../model/ViewTree';
import { ViewProvider } from '../provider/ViewProvider';
import { PrismPanelState } from '../core/PrismPanelState';

/** 摊平后的一行。key 是「根序号-子序号-…」形式的路径，用来记录展开状态。 */
interface FlatRow {
  key: string;
  node: ViewNode;
  hasChildren: boolean;
  expanded: boolean;
}

/**
 * 视图面板。树只在需要时采集——采集是同步调用，大页面可能上百毫秒，
 * 自动执行会明显拖慢面板自身。
 */
@Component
export struct ViewPanel {
  // 原始树根节点。不放进 @State，避免对整棵树做深度监听
  @State rows: FlatRow[] = [];
  @State stats: ViewStats = { total: 0, maxDepth: 0, maxChildren: 0, elapsedMs: 0 };
  @State error: string = '';
  @State busy: boolean = false;
  @State collected: boolean = false;
  @State picked: FlatRow[] = [];
  private roots: ViewNode[] = [];
  // 已展开节点的路径集合
  private expandedKeys: string[] = [];
  private density: number = 0;

  /** 取一次屏幕像素密度，用于 px 换算 vp。取不到按 1 处理。 */
  private ensureDensity(): void {
    if (this.density > 0) {
      return;
    }
    try {
      const d: number = display.getDefaultDisplaySync().densityPixels;
      this.density = d > 0 ? d : 1;
    } catch (e) {
      this.density = 1;
    }
  }

  /** px 转 vp 取整。 */
  private vp(px: number): number {
    return Math.round(px / this.density);
  }

  /** 有上次的采集结果就直接复用，省一次采集。 */
  aboutToAppear(): void {
    const prev: ViewResult | null = ViewProvider.last();
    if (prev !== null) {
      this.restore(prev);
    }
  }

  /** 用缓存结果重建列表。 */
  private restore(r: ViewResult): void {
    this.ensureDensity();
    this.roots = r.roots;
    this.stats = r.stats;
    this.expandedKeys = [];
    for (let i = 0; i < r.roots.length; i++) {
      this.collectDefault(r.roots[i], i.toString(), 0);
    }
    this.rebuildRows();
    this.collected = true;
  }

  /** 重新采集并重建列表。 */
  private reload(): void {
    this.busy = true;
    this.picked = [];
    this.ensureDensity();
    const r: ViewResult = ViewProvider.collect(this.getUIContext());
    this.error = r.error;
    this.roots = r.roots;
    this.stats = r.stats;
    this.expandedKeys = [];
    for (let i = 0; i < r.roots.length; i++) {
      this.collectDefault(r.roots[i], i.toString(), 0);
    }
    this.rebuildRows();
    this.busy = false;
    this.collected = true;
  }

  /**
     * 默认展开前几层。深度超过 2、或者子节点超过 30 就停——
     * 否则一打开就是几千行，既慢又没法看。
     */
  private collectDefault(n: ViewNode, path: string, depth: number): void {
    if (depth > 2) {
      return;
    }
    if (n.children.length === 0 || n.children.length > 30) {
      return;
    }
    this.expandedKeys.push(path);
    for (let i = 0; i < n.children.length; i++) {
      this.collectDefault(n.children[i], path + '-' + i, depth + 1);
    }
  }

  /** 展开或收起一个节点。 */
  private toggle(key: string, node: ViewNode): void {
    if (node.children.length === 0) {
      return;
    }
    const idx: number = this.expandedKeys.indexOf(key);
    if (idx >= 0) {
      this.expandedKeys.splice(idx, 1);
    } else {
      this.expandedKeys.push(key);
    }
    this.rebuildRows();
  }

  /**
     * 选中节点。最多保留两个（A 与 B），点第三个时把最早的挤出去；
     * 点已选中的同一个则取消选中。
     */
  private pick(row: FlatRow): void {
    const next: FlatRow[] = [];
    let hit: boolean = false;
    for (let i = 0; i < this.picked.length; i++) {
      if (this.picked[i].key === row.key) {
        hit = true;
      } else {
        next.push(this.picked[i]);
      }
    }
    if (!hit) {
      next.push(row);
      while (next.length > 2) {
        next.shift();
      }
    }
    this.picked = next;
  }

  private isPicked(row: FlatRow): boolean {
    for (let i = 0; i < this.picked.length; i++) {
      if (this.picked[i].key === row.key) {
        return true;
      }
    }
    return false;
  }

  /** 节点的尺寸与位置文案。 */
  private sizeText(n: ViewNode): string {
    const b: RectBox | null = n.box;
    if (b === null) {
      return '区域未知';
    }
    return `${this.vp(rectWidth(b))}×${this.vp(rectHeight(b))} @(${this.vp(b.x1)},${this.vp(b.y1)})`;
  }

  /**
     * 两个选中节点的间距。按三种关系分别算：一个在另一个内部给四边内边距，
     * 互不包含给水平与垂直距离，重叠则明确说重叠。
     */
  private gapText(): string {
    if (this.picked.length < 2) {
      return '';
    }
    const a: RectBox | null = this.picked[0].node.box;
    const b: RectBox | null = this.picked[1].node.box;
    if (a === null || b === null) {
      return '两个节点都缺少绘制区域信息，无法度量';
    }
    const aHasB: boolean = b.x1 >= a.x1 && b.y1 >= a.y1 && b.x2 <= a.x2 && b.y2 <= a.y2;
    const bHasA: boolean = a.x1 >= b.x1 && a.y1 >= b.y1 && a.x2 <= b.x2 && a.y2 <= b.y2;
    if (aHasB) {
      return `B 在 A 内  左 ${this.vp(b.x1 - a.x1)} · 上 ${this.vp(b.y1 - a.y1)}`
        + ` · 右 ${this.vp(a.x2 - b.x2)} · 下 ${this.vp(a.y2 - b.y2)}（vp）`;
    }
    if (bHasA) {
      return `A 在 B 内  左 ${this.vp(a.x1 - b.x1)} · 上 ${this.vp(a.y1 - b.y1)}`
        + ` · 右 ${this.vp(b.x2 - a.x2)} · 下 ${this.vp(b.y2 - a.y2)}（vp）`;
    }
    let hText: string = '';
    if (a.x2 <= b.x1) {
      hText = `水平 ${this.vp(b.x1 - a.x2)}`;
    } else if (b.x2 <= a.x1) {
      hText = `水平 ${this.vp(a.x1 - b.x2)}`;
    } else {
      hText = '水平重叠';
    }
    const vText: string = a.y2 <= b.y1 ? `垂直 ${this.vp(b.y1 - a.y2)}`
      : (b.y2 <= a.y1 ? `垂直 ${this.vp(a.y1 - b.y2)}` : '垂直重叠');
    return `A→B  ${hText} · ${vText}（vp）`;
  }

  /** 按当前展开状态把树摊平成列表。 */
  private rebuildRows(): void {
    const out: FlatRow[] = [];
    for (let i = 0; i < this.roots.length; i++) {
      this.visit(this.roots[i], i.toString(), out);
    }
    this.rows = out;
  }

  /** 递归摊平。只有展开的节点才继续往下走。 */
  private visit(n: ViewNode, path: string, out: FlatRow[]): void {
    const hasKids: boolean = n.children.length > 0;
    const isExp: boolean = this.expandedKeys.indexOf(path) >= 0;
    const row: FlatRow = { key: path, node: n, hasChildren: hasKids, expanded: isExp };
    out.push(row);
    if (hasKids && isExp) {
      for (let i = 0; i < n.children.length; i++) {
        this.visit(n.children[i], path + '-' + i, out);
      }
    }
  }

  build() {
    Column() {
      Row() {
        ViewStatCell({ label: '节点', value: `${this.stats.total}`, bad: this.stats.total >= MAX_TOTAL_NODES, suffix: `/ ${MAX_TOTAL_NODES}` })
        ViewStatCell({ label: '深度', value: `${this.stats.maxDepth}`, bad: this.stats.maxDepth >= MAX_DEPTH, suffix: `/ ${MAX_DEPTH}` })
        ViewStatCell({ label: '最大子数', value: `${this.stats.maxChildren}`, bad: this.stats.maxChildren > MAX_CHILDREN, suffix: `/ ${MAX_CHILDREN}` })
        ViewStatCell({ label: '耗时', value: `${this.stats.elapsedMs}ms`, bad: this.stats.elapsedMs > 300, suffix: '' })
        Text('点选')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ left: 5, right: 5, top: 6, bottom: 6 })
          .onClick(() => {
            PrismPanelState.setSelect(true);
          })
        Text('网格')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ left: 5, right: 5, top: 6, bottom: 6 })
          .onClick(() => {
            PrismPanelState.setGrid(true);
          })
        Text('刷新')
          .fontSize(10)
          .fontColor('#4A90D9')
          .padding({ left: 5, right: 5, top: 6, bottom: 6 })
          .onClick(() => {
            this.reload();
          })
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 6, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      if (this.picked.length > 0) {
        this.PickedBar()
        Divider().color('#EEEEEE')
      }

      if (this.error !== '') {
        Column() {
          Text(this.error)
            .fontSize(12)
            .fontColor('#E64545')
          Text('请确认已在 onWindowStageCreate 中调用 Prism.init')
            .fontSize(10)
            .fontColor('#999999')
            .margin({ top: 6 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.busy) {
        Column() {
          Text('采集中…').fontSize(12).fontColor('#999999')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.collected) {
        Column({ space: 10 }) {
          Text('视图树')
            .fontSize(13)
            .fontColor('#333333')
            .fontWeight(FontWeight.Medium)
          Text('采集是一次同步调用，大页面可能耗时上百毫秒，\n所以不自动执行 —— 需要时点下面按钮。')
            .fontSize(11)
            .fontColor('#999999')
            .textAlign(TextAlign.Center)
            .lineHeight(16)
          Button('采集当前视图树')
            .fontSize(12)
            .height(32)
            .backgroundColor('#4A90D9')
            .fontColor(Color.White)
            .type(ButtonType.Normal)
            .borderRadius(6)
            .padding({ left: 16, right: 16 })
            .onClick(() => {
              this.reload();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.rows, (row: FlatRow) => {
            ListItem() {
              this.RowItem(row)
            }
            .onClick(() => {
              this.pick(row);
            })
          }, (row: FlatRow) => `${row.key}${row.expanded ? 'e' : 'c'}`)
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

  /** 一行节点：展开箭头、类型、id、尺寸、子节点数。超出限制的标红。 */
  @Builder
  RowItem(row: FlatRow) {
    Row({ space: 3 }) {
      Text(row.hasChildren ? (row.expanded ? '▾' : '▸') : '·')
        .fontSize(10)
        .fontColor('#CCCCCC')
        .width(14)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.toggle(row.key, row.node);
        })

      Text(row.node.type)
        .fontSize(11)
        .fontColor(row.node.oversize ? '#E64545' : '#333333')
        .fontWeight(row.node.oversize ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (row.node.id !== '') {
        Text(`#${row.node.id}`)
          .fontSize(9)
          .fontColor('#4A90D9')
          .maxLines(1)
      }

      if (row.node.box !== null) {
        Text(`${this.vp(rectWidth(row.node.box))}×${this.vp(rectHeight(row.node.box))}`)
          .fontSize(8)
          .fontColor('#AAAAAA')
          .maxLines(1)
      }

      if (row.node.childCount > 0) {
        Text(`${row.node.childCount}`)
          .fontSize(9)
          .fontColor(row.node.childCount > MAX_CHILDREN ? '#E64545' : '#BBBBBB')
      }
    }
    .width('100%')
    .padding({ left: 8 + row.node.depth * 11, right: 8, top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.isPicked(row) ? '#EAF3FF' : Color.Transparent)
  }

  /** 选中提示条：显示 A / B 的尺寸，两个都选上时显示两者间距。 */
  @Builder
  PickedBar() {
    Column({ space: 3 }) {
      Row({ space: 8 }) {
        ForEach(this.picked, (row: FlatRow, i: number) => {
          Text(`${i === 0 ? 'A' : 'B'} ${this.sizeText(row.node)}`)
            .fontSize(9)
            .fontColor('#4A90D9')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }, (row: FlatRow) => row.key)

        Text('清空')
          .fontSize(9)
          .fontColor('#999999')
          .onClick(() => {
            this.picked = [];
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.picked.length === 2) {
        Text(this.gapText())
          .fontSize(10)
          .fontColor('#333333')
          .width('100%')
      } else {
        Text('再点一个节点，显示两者间距')
          .fontSize(9)
          .fontColor('#AAAAAA')
          .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .backgroundColor('#F5F9FF')
    .alignItems(HorizontalAlign.Start)
  }
}

/** 顶部的一个体检指标格。bad 为 true 时数值标红。 */
@Component
struct ViewStatCell {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop suffix: string = '';
  @Prop bad: boolean = false;

  build() {
    Column({ space: 1 }) {
      Row({ space: 1 }) {
        Text(this.value)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.bad ? '#E64545' : '#333333')
        if (this.suffix !== '') {
          Text(this.suffix)
            .fontSize(8)
            .fontColor(this.bad ? '#E64545' : '#BBBBBB')
        }
      }
      Text(this.label)
        .fontSize(9)
        .fontColor('#999999')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}
