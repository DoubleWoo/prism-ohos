/**
 * 点选层。整层接收点击，把坐标换算成 px 后反查组件树，
 * 命中的节点用红框标出，底部卡片显示类型、id、尺寸、位置和层级链。
 */
import { UIContext } from '@kit.ArkUI';
import { PrismPanelState } from '../core/PrismPanelState';
import { ViewProvider, HitResult } from '../provider/ViewProvider';
import { RectBox, ViewNode, ViewResult, rectWidth, rectHeight } from '../model/ViewTree';
import { Logger } from '../utils/Logger';

const COLOR_MARK: string = '#E64545';
// 顶部工具条高度，落在这里的点击不参与选中
const TOP_BAR_VP: number = 34;
// 工具条右侧关闭按钮的点击区宽度
const CLOSE_ZONE_VP: number = 110;
// 底部信息卡片区域，落在这里的点击不参与选中
const CARD_ZONE_VP: number = 90;

/**
 * 点选覆盖层。留了三块保留区：顶部工具条、右上关闭区、底部信息卡，
 * 免得用户想关掉时反而选中了面板自己的控件。
 */
@Component
export struct SelectOverlay {
  @State private hasHit: boolean = false;
  @State private missText: string = '';
  @State private hitType: string = '';
  @State private hitId: string = '';
  @State private hitContent: string = '';
  @State private hitPath: string = '';
  @State private hitSize: string = '';
  @State private hitPos: string = '';
  @State private mkX: number = 0;
  @State private mkY: number = 0;
  @State private mkW: number = 0;
  @State private mkH: number = 0;

  /** 没有缓存的组件树就先采一次，否则点选无从查起。 */
  aboutToAppear(): void {
    if (ViewProvider.last() === null) {
      const r: ViewResult = ViewProvider.collect(this.getUIContext());
      if (r.error !== '') {
        this.missText = '组件树采集失败，无法点选';
      }
    }
  }

  /** 分发点击：先判断是否落在保留区，剩下的才当作「选中组件」。 */
  private dispatch(ev: ClickEvent): void {
    const ui: UIContext = this.getUIContext();
    const scr = PrismPanelState.getScreen();
    const wvp: number = scr.wpx > 0 ? ui.px2vp(scr.wpx) : 0;
    const hvp: number = scr.hpx > 0 ? ui.px2vp(scr.hpx) : 0;

    if (ev.y < TOP_BAR_VP) {
      if (wvp > 0 && ev.x > wvp - CLOSE_ZONE_VP) {
        this.close();
      }
      return;
    }
    if (hvp > 0 && ev.y > hvp - CARD_ZONE_VP) {
      return;
    }
    this.pick(ev);
  }

  /**
     * 反查组件。用 windowX / windowY 而不是 x / y —— 后者是相对当前层的坐标，
     * 而组件树的矩形以窗口为原点，两者差一个窗口内边距。
     */
  private pick(ev: ClickEvent): void {
    const ui: UIContext = this.getUIContext();
    const vpX: number = ev.windowX !== undefined ? ev.windowX : ev.x;
    const vpY: number = ev.windowY !== undefined ? ev.windowY : ev.y;
    const px: number = ui.vp2px(vpX);
    const py: number = ui.vp2px(vpY);
    const offXpx: number = ui.vp2px(vpX - ev.x);
    const offYpx: number = ui.vp2px(vpY - ev.y);

    const r: HitResult | null = ViewProvider.hitTest(px, py, ui);
    if (r === null) {
      this.hasHit = false;
      this.missText = `这一处没有组件（(${Math.round(vpX)}, ${Math.round(vpY)})vp）`;
      return;
    }
    const n: ViewNode = r.node;
    const b: RectBox | null = n.box;
    this.hitType = n.type;
    this.hitId = n.id;
    this.hitContent = n.content;
    this.hitPath = r.path;
    this.missText = '';
    if (b !== null) {
      this.hitSize = `${Math.round(ui.px2vp(rectWidth(b)))}×${Math.round(ui.px2vp(rectHeight(b)))}vp`;
      this.hitPos = `@(${Math.round(ui.px2vp(b.x1))}, ${Math.round(ui.px2vp(b.y1))})`;
      this.mkX = b.x1 - offXpx;
      this.mkY = b.y1 - offYpx;
      this.mkW = rectWidth(b);
      this.mkH = rectHeight(b);
    } else {
      this.hitSize = '区域未知';
      this.hitPos = '';
      this.mkW = 0;
      this.mkH = 0;
    }
    this.hasHit = true;
    Logger.info(`[select] hit ${n.type} #${n.id} at (${px},${py})px`);
  }

  /** 退出点选并回到面板。 */
  private close(): void {
    PrismPanelState.setSelect(false);
    PrismPanelState.setOpen(true);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.hasHit && this.mkW > 0 && this.mkH > 0) {
        Column()
          .width(`${this.mkW}px`)
          .height(`${this.mkH}px`)
          .position({ x: `${this.mkX}px`, y: `${this.mkY}px` })
          .border({ width: 1.5, color: COLOR_MARK })
          .backgroundColor('rgba(230, 69, 69, 0.08)')
          .hitTestBehavior(HitTestMode.None)
      }

      Row({ space: 6 }) {
        Text('点选')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Text(this.hasHit ? '再点别处继续定位' : '轻点屏幕上的任意组件')
          .fontSize(9)
          .fontColor('#C9D4E0')
          .layoutWeight(1)
        Text('关闭')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_MARK)
          .borderRadius(3)
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor('#CC222633')
      .alignItems(VerticalAlign.Center)

      Column() {
        Blank()
        if (this.hasHit) {
          this.Card()
        } else if (this.missText !== '') {
          Text(this.missText)
            .fontSize(10)
            .fontColor('#FFFFFF')
            .padding(10)
            .backgroundColor('#CC222633')
            .borderRadius(6)
            .margin({ left: 10, right: 10, bottom: 16 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: 14 })
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .id('prism_select_root')
    .onClick((ev: ClickEvent) => {
      this.dispatch(ev);
    })
  }

  /** 底部信息卡：类型、id、尺寸与位置、文本内容、层级链。 */
  @Builder
  Card() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(this.hitType)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.hitId !== '') {
          Text(`#${this.hitId}`)
            .fontSize(10)
            .fontColor('#7FC4FF')
            .maxLines(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Text(this.hitSize)
          .fontSize(10)
          .fontColor('#FFFFFF')
        Text(this.hitPos)
          .fontSize(10)
          .fontColor('#C9D4E0')
      }
      .width('100%')

      if (this.hitContent !== '') {
        Text(`内容：${this.hitContent}`)
          .fontSize(10)
          .fontColor('#C9D4E0')
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      Text(this.hitPath)
        .fontSize(9)
        .fontColor('#9AA7B8')
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor('#E6222633')
    .alignItems(HorizontalAlign.Start)
  }
}
