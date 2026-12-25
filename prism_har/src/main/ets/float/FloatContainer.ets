/**
 * 悬浮球宿主。浮层根节点有两种形态：
 * 收起时只占 48vp（正好是球的尺寸，不会挡住宿主界面的点击）；
 * 展开时铺满全屏，承载面板、网格线或点选层。
 */
import { display, UIContext } from '@kit.ArkUI';
import { FloatPanel } from './FloatPanel';
import { GridOverlay } from './GridOverlay';
import { SelectOverlay } from './SelectOverlay';
import { PrismPanelState, ScreenSize } from '../core/PrismPanelState';

// 球的直径，也是收起态根节点的尺寸——根节点多大，触摸拦截范围就多大
const BALL_SIZE_VP: number = 48;
// 球吸附到屏幕边缘时留的间距
const BALL_MARGIN_VP: number = 16;
// 初始位置避开底部手势区
const BOTTOM_SAFE_VP: number = 48;
// 吸附动画时长
const SNAP_DURATION_MS: number = 180;
// 移动超过 4vp 才算拖动，否则按点击处理
const PAN_DISTANCE_VP: number = 4;

/**
 * 悬浮球与浮层的根组件。位置用 vp 保存，渲染时换算成 px 再减掉自身尺寸的一半，
 * 这样无论球停在哪，Overlay 的坐标系都能把它摆到正确位置。
 */
@Component
struct FloatPanelHost {
  @State panelOpen: boolean = PrismPanelState.isOpen();
  @State gridOn: boolean = PrismPanelState.isGrid();
  @State selectOn: boolean = PrismPanelState.isSelect();
  @State private ballXvp: number = 0;
  @State private ballYvp: number = 0;
  @State private dragging: boolean = false;

  // 拖动起点（vp），onActionUpdate 里以它为基准加偏移
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private screenWvp: number = 360;
  private screenHvp: number = 780;
  private screenWpx: number = 1080;
  private ballPx: number = 144;
  private panelListener: () => void = (): void => {};
  private screenListener: (s: ScreenSize) => void = (): void => {};

  /** 订阅面板状态与窗口尺寸，并按当前屏幕把球摆到右下角。 */
  aboutToAppear(): void {
    this.panelOpen = PrismPanelState.isOpen();
    this.gridOn = PrismPanelState.isGrid();
    this.selectOn = PrismPanelState.isSelect();
    this.panelListener = (): void => {
      this.panelOpen = PrismPanelState.isOpen();
      this.gridOn = PrismPanelState.isGrid();
      this.selectOn = PrismPanelState.isSelect();
    };
    PrismPanelState.subscribe(this.panelListener);

    this.screenListener = (s: ScreenSize): void => {
      this.applyScreen(s.wpx, s.hpx, false);
    };
    PrismPanelState.subscribeScreen(this.screenListener);

    const cur: ScreenSize = PrismPanelState.getScreen();
    if (cur.wpx > 0 && cur.hpx > 0) {
      this.applyScreen(cur.wpx, cur.hpx, true);
    } else {
      this.layoutBallWithDisplay();
    }
  }

  /** 退订，避免组件销毁后仍被回调。 */
  aboutToDisappear(): void {
    PrismPanelState.unsubscribe(this.panelListener);
    PrismPanelState.unsubscribeScreen(this.screenListener);
  }

  /**
     * 应用窗口尺寸。reposition 为 true 时把球重置到右下角（首次布局、旋转后）；
     * 为 false 时只把当前位置夹回可视范围内（分屏导致的尺寸变化）。
     */
  private applyScreen(wpx: number, hpx: number, reposition: boolean): void {
    try {
      const ui: UIContext = this.getUIContext();
      this.screenWpx = wpx;
      this.ballPx = ui.vp2px(BALL_SIZE_VP);
      this.screenWvp = ui.px2vp(wpx);
      this.screenHvp = ui.px2vp(hpx);
    } catch (e) {
      return;
    }
    if (reposition) {
      this.ballXvp = this.screenWvp - BALL_SIZE_VP - BALL_MARGIN_VP;
      this.ballYvp = this.screenHvp - BALL_SIZE_VP - BALL_MARGIN_VP - BOTTOM_SAFE_VP;
    } else {
      this.ballXvp = this.clampX(this.ballXvp);
      this.ballYvp = this.clampY(this.ballYvp);
    }
  }

  /** 窗口尺寸还没上报时的兜底：直接用默认显示器的尺寸布局。 */
  private layoutBallWithDisplay(): void {
    try {
      const disp: display.Display = display.getDefaultDisplaySync();
      this.applyScreen(disp.width, disp.height, true);
    } catch (e) {
    }
  }

  /**
     * 换算成 Overlay 需要的 px 坐标。根节点按居中对齐摆放，所以要减掉
     * （屏幕宽 - 球宽）/ 2，球心才能落在期望位置。
     */
  private posX(): string {
    const ui: UIContext = this.getUIContext();
    const centerOffsetPx: number = (this.screenWpx - this.ballPx) / 2;
    return `${Math.round(ui.vp2px(this.ballXvp) - centerOffsetPx)}px`;
  }

  private posY(): string {
    const ui: UIContext = this.getUIContext();
    const centerOffsetPy: number = (ui.vp2px(this.screenHvp) - this.ballPx) / 2;
    return `${Math.round(ui.vp2px(this.ballYvp) - centerOffsetPy)}px`;
  }

  /** 把 x 夹在屏幕范围内。 */
  private clampX(x: number): number {
    const max: number = this.screenWvp - BALL_SIZE_VP;
    return x < 0 ? 0 : (x > max ? max : x);
  }

  private clampY(y: number): number {
    const max: number = this.screenHvp - BALL_SIZE_VP;
    return y < 0 ? 0 : (y > max ? max : y);
  }

  /**
     * 松手后吸附到最近的一侧。已经在目标位置就不做动画，避免无意义抖动。
     */
  private snapToEdge(): void {
    const leftX: number = BALL_MARGIN_VP;
    const rightX: number = this.screenWvp - BALL_SIZE_VP - BALL_MARGIN_VP;
    const targetX: number = (this.ballXvp + BALL_SIZE_VP / 2) < (this.screenWvp / 2) ? leftX : rightX;
    if (Math.abs(targetX - this.ballXvp) < 0.5) {
      return;
    }
    this.getUIContext().animateTo({
      duration: SNAP_DURATION_MS,
      curve: Curve.FastOutSlowIn
    }, () => {
      this.ballXvp = targetX;
    });
  }

  build() {
    Stack() {
      if (this.selectOn) {
        SelectOverlay()
      } else if (this.gridOn) {
        GridOverlay()
      } else if (this.panelOpen) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#40000000')
          .onClick(() => {
            PrismPanelState.setOpen(false);
          })

        FloatPanel()
      } else {
        Column() {
          Text('P')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F2F4F8')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .borderRadius(BALL_SIZE_VP / 2)
        .backgroundColor('#E6222633')
        .scale({ x: this.dragging ? 1.08 : 1, y: this.dragging ? 1.08 : 1 })
        .gesture(
          PanGesture({ fingers: 1, distance: PAN_DISTANCE_VP })
            .onActionStart(() => {
              this.dragStartX = this.ballXvp;
              this.dragStartY = this.ballYvp;
              this.dragging = true;
            })
            .onActionUpdate((event: GestureEvent) => {
              this.ballXvp = this.clampX(this.dragStartX + event.offsetX);
              this.ballYvp = this.clampY(this.dragStartY + event.offsetY);
            })
            .onActionEnd(() => {
              this.dragging = false;
              this.snapToEdge();
            })
            .onActionCancel(() => {
              this.dragging = false;
              this.snapToEdge();
            })
        )
        .onClick(() => {
          if (!this.panelOpen) {
            PrismPanelState.setOpen(true);
          }
        })
      }
    }
    .width(this.gridOn || this.panelOpen || this.selectOn ? '100%' : `${BALL_SIZE_VP}vp`)
    .height(this.gridOn || this.panelOpen || this.selectOn ? '100%' : `${BALL_SIZE_VP}vp`)
    .id('prism_float_root')
    .backgroundColor(this.gridOn || this.panelOpen || this.selectOn ? Color.Transparent : '#00000000')
    .alignContent(Alignment.Center)
    .position(this.gridOn || this.panelOpen || this.selectOn
      ? { x: 0, y: 0 }
      : { x: this.posX(), y: this.posY() })
  }
}

@Builder
export function FloatPanelBuilder(params: Object) {
  FloatPanelHost()
}
