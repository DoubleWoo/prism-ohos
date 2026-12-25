/**
 * 网格线覆盖层。用 Canvas 一次画完：细线一格、每 8 格一条粗线、中心红色十字、
 * 左右绿色安全边距线，左侧配标尺数字，方便直接量间距和边距。
 */
import { PrismPanelState } from '../core/PrismPanelState';

// 细网格线，透明度很低，开启后仍能看清界面
const COLOR_MINOR: string = 'rgba(74, 144, 217, 0.16)';
const COLOR_MAJOR: string = 'rgba(74, 144, 217, 0.42)';
const COLOR_CENTER: string = 'rgba(230, 69, 69, 0.45)';
const COLOR_SAFE: string = 'rgba(45, 180, 120, 0.55)';
const COLOR_LABEL: string = 'rgba(120, 140, 160, 0.85)';
// 每 8 格画一条粗线
const MAJOR_EVERY: number = 8;
// 左右安全边距参考线的位置
const SAFE_MARGIN_VP: number = 16;

/**
 * 网格覆盖层。点击空白处关闭，顶部工具条可切换 4 / 8 / 16 的格距。
 */
@Component
export struct GridOverlay {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  @State private step: number = 8;
  @State private sizeText: string = '';

  aboutToAppear(): void {
    const s = PrismPanelState.getScreen();
    if (s.wpx > 0 && s.hpx > 0) {
      this.updateSizeText(s.wpx, s.hpx);
    }
  }

  /**
     * 全量重绘。分四层画：细线、粗线、中心十字、安全边距，最后补左侧标尺数字。
     * 只在尺寸变化或格距切换时调用，不参与每帧渲染。
     */
  private draw(): void {
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const step: number = this.step;
    const major: number = step * MAJOR_EVERY;

    this.ctx.beginPath();
    this.ctx.lineWidth = 0.5;
    this.ctx.strokeStyle = COLOR_MINOR;
    for (let x = step; x < w; x += step) {
      if (Math.abs(x % major) < 0.01) {
        continue;
      }
      this.ctx.moveTo(x, 0);
      this.ctx.lineTo(x, h);
    }
    for (let y = step; y < h; y += step) {
      if (Math.abs(y % major) < 0.01) {
        continue;
      }
      this.ctx.moveTo(0, y);
      this.ctx.lineTo(w, y);
    }
    this.ctx.stroke();

    this.ctx.beginPath();
    this.ctx.lineWidth = 1;
    this.ctx.strokeStyle = COLOR_MAJOR;
    for (let x = major; x < w; x += major) {
      this.ctx.moveTo(x, 0);
      this.ctx.lineTo(x, h);
    }
    for (let y = major; y < h; y += major) {
      this.ctx.moveTo(0, y);
      this.ctx.lineTo(w, y);
    }
    this.ctx.stroke();

    this.ctx.beginPath();
    this.ctx.lineWidth = 1;
    this.ctx.strokeStyle = COLOR_CENTER;
    this.ctx.moveTo(w / 2, 0);
    this.ctx.lineTo(w / 2, h);
    this.ctx.moveTo(0, h / 2);
    this.ctx.lineTo(w, h / 2);
    this.ctx.stroke();

    this.ctx.beginPath();
    this.ctx.lineWidth = 1;
    this.ctx.strokeStyle = COLOR_SAFE;
    this.ctx.moveTo(SAFE_MARGIN_VP, 0);
    this.ctx.lineTo(SAFE_MARGIN_VP, h);
    this.ctx.moveTo(w - SAFE_MARGIN_VP, 0);
    this.ctx.lineTo(w - SAFE_MARGIN_VP, h);
    this.ctx.stroke();

    this.ctx.fillStyle = COLOR_LABEL;
    this.ctx.font = '9vp sans-serif';
    this.ctx.textAlign = 'left';
    this.ctx.textBaseline = 'top';
    let n: number = major;
    for (let y = major; y < h; y += major) {
      this.ctx.fillText(`${n}`, 2, y + 1);
      n += major;
    }

    this.sizeText = `${Math.round(w)}×${Math.round(h)}vp`;
  }

  /** 顶部显示的屏幕尺寸。换算失败时退回 px。 */
  private updateSizeText(wpx: number, hpx: number): void {
    try {
      const ui = this.getUIContext();
      this.sizeText = `${Math.round(ui.px2vp(wpx))}×${Math.round(ui.px2vp(hpx))}vp`;
    } catch (e) {
      this.sizeText = `${Math.round(wpx)}×${Math.round(hpx)}px`;
    }
  }

  /** 切换格距并重绘。 */
  private setStep(v: number): void {
    if (this.step === v) {
      return;
    }
    this.step = v;
    this.draw();
  }

  /** 格距切换按钮，选中态高亮。 */
  @Builder
  StepButton(label: string, v: number) {
    Text(label)
      .fontSize(10)
      .fontColor(this.step === v ? '#FFFFFF' : '#C9D4E0')
      .backgroundColor(this.step === v ? '#4A90D9' : '#00000000')
      .borderRadius(3)
      .padding({ left: 7, right: 7, top: 3, bottom: 3 })
      .onClick(() => {
        this.setStep(v);
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#01000000')
        .onClick(() => {
          PrismPanelState.setGrid(false);
        })

      Canvas(this.ctx)
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.draw();
        })
        // 尺寸变化后延迟重绘：Canvas 的宽高要等布局稳定才准确
        .onAreaChange(() => {
          setTimeout(() => {
            this.draw();
          }, 60);
        })

      Row({ space: 6 }) {
        Text('网格')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Text(this.sizeText)
          .fontSize(9)
          .fontColor('#C9D4E0')
        Blank()
        this.StepButton('4', 4)
        this.StepButton('8', 8)
        this.StepButton('16', 16)
        Text('关闭')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .backgroundColor('#E64545')
          .borderRadius(3)
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .onClick(() => {
            PrismPanelState.setGrid(false);
          })
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor('#CC222633')
    }
    .width('100%')
    .height('100%')
    .id('prism_grid_root')
  }
}
