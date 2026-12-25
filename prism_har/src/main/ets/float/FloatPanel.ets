/**
 * 面板本体。顶部是标题、当前页面路由和关闭按钮，下面按 7 个 tab 组织各功能模块。
 */
import { ViewPanel } from '../ui/ViewPanel';
import { PrismDataPanel } from '../ui/PrismDataPanel';
import { FilePanel } from '../ui/FilePanel';
import { SystemPanel } from '../ui/SystemPanel';
import { CrashPanel } from '../ui/CrashPanel';
import { PerfPanel } from '../ui/PerfPanel';
import { NetPanel } from '../ui/NetPanel';
import { PrismConfig } from '../core/PrismConfig';
import { PrismPanelState } from '../core/PrismPanelState';
import { RouteProvider, RouteInfo } from '../provider/RouteProvider';

// 路由轮询间隔。取当前路由没有回调通知，只能定时读
const ROUTE_POLL_MS: number = 1000;

/**
 * 面板组件。tab 内容按需构建：只有被点开过的 tab 才真正创建，
 * 避免一打开面板就把 7 个模块全部初始化。
 */
@Component
export struct FloatPanel {
  // 记录哪些 tab 被访问过，首次访问才构建内容
  @State visited: boolean[] = [true, false, false, false, false, false, false];
  @State private routeShort: string = '';
  @State private routeFullPath: string = '';
  @State private routeDepth: number = 0;
  @State private routeFull: boolean = false;
  private routeTimer: number = -1;

  /** 启动路由轮询。 */
  aboutToAppear(): void {
    this.refreshRoute();
    this.routeTimer = setInterval(() => {
      this.refreshRoute();
    }, ROUTE_POLL_MS);
  }

  /** 停掉路由轮询。 */
  aboutToDisappear(): void {
    if (this.routeTimer >= 0) {
      clearInterval(this.routeTimer);
      this.routeTimer = -1;
    }
  }

  /** 读一次路由，有变化才写状态，避免每秒都触发重绘。 */
  private refreshRoute(): void {
    const r: RouteInfo = RouteProvider.current(this.getUIContext());
    const nextShort: string = r.ok ? (r.name !== '' ? r.name : RouteProvider.short(r.path)) : '';
    const nextFull: string = r.ok ? r.path : '';
    const nextDepth: number = r.ok ? r.depth : 0;
    if (nextShort !== this.routeShort || nextDepth !== this.routeDepth || nextFull !== this.routeFullPath) {
      this.routeShort = nextShort;
      this.routeFullPath = nextFull;
      this.routeDepth = nextDepth;
    }
  }

  /**
     * 标题栏上的路由文案。默认只显示页面名，多级页面带上层数，点一下切换成完整路径。
     */
  private routeLabel(): string {
    if (this.routeShort === '') {
      return '页面 —';
    }
    if (this.routeFull) {
      return this.routeFullPath;
    }
    return this.routeDepth > 1 ? `${this.routeShort} +${this.routeDepth - 1}` : this.routeShort;
  }

  /** 标记 tab 已访问。用新数组替换，保证 @State 能感知到变化。 */
  private markVisited(index: number): void {
    if (index < 0 || index >= this.visited.length || this.visited[index]) {
      return;
    }
    const next: boolean[] = [];
    for (let i = 0; i < this.visited.length; i++) {
      next.push(i === index ? true : this.visited[i]);
    }
    this.visited = next;
  }

  build() {
    Column() {
      Row() {
        Text('PRISM')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
        Text(' · DEBUG ONLY')
          .fontSize(10)
          .fontColor('#E64545')
        Blank()
        Text(this.routeLabel())
          .fontSize(9)
          .fontColor(this.routeShort === '' ? '#CCCCCC' : '#4A90D9')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '45%' })
          .padding({ left: 6, right: 6, top: 6, bottom: 6 })
          .onClick(() => {
            if (this.routeShort === '') {
              return;
            }
            this.routeFull = !this.routeFull;
          })
        Stack() {
          Rect()
            .width(13)
            .height(1.6)
            .fill('#666666')
            .rotate({ angle: 45 })
          Rect()
            .width(13)
            .height(1.6)
            .fill('#666666')
            .rotate({ angle: -45 })
        }
        .width(40)
        .height(40)
        .onClick(() => {
          PrismPanelState.setOpen(false);
        })
      }
      .width('100%')
      .padding({ left: 14, right: 6, top: 6, bottom: 4 })

      Divider().color('#EEEEEE')

      Tabs({ barPosition: BarPosition.Start }) {
        TabContent() {
          if (this.visited[0]) {
            if (PrismConfig.modules.view) {
              ViewPanel()
            } else {
              PanelPlaceholder({ title: '视图', modOn: false })
            }
          }
        }.tabBar('视图')

        TabContent() {
          if (this.visited[1]) {
            if (PrismConfig.modules.data) {
              PrismDataPanel()
            } else {
              PanelPlaceholder({ title: '数据', modOn: false })
            }
          }
        }.tabBar('数据')

        TabContent() {
          if (this.visited[2]) {
            if (PrismConfig.modules.file) {
              FilePanel()
            } else {
              PanelPlaceholder({ title: '文件', modOn: false })
            }
          }
        }.tabBar('文件')

        TabContent() {
          if (this.visited[3]) {
            if (PrismConfig.modules.crash) {
              CrashPanel()
            } else {
              PanelPlaceholder({ title: '崩溃', modOn: false })
            }
          }
        }.tabBar('崩溃')

        TabContent() {
          if (this.visited[4]) {
            if (PrismConfig.modules.perf) {
              PerfPanel()
            } else {
              PanelPlaceholder({ title: '性能', modOn: false })
            }
          }
        }.tabBar('性能')

        TabContent() {
          if (this.visited[5]) {
            if (PrismConfig.modules.net) {
              NetPanel()
            } else {
              PanelPlaceholder({ title: '网络', modOn: false })
            }
          }
        }.tabBar('网络')

        TabContent() {
          if (this.visited[6]) {
            if (PrismConfig.modules.system) {
              SystemPanel()
            } else {
              PanelPlaceholder({ title: '系统', modOn: false })
            }
          }
        }.tabBar('系统')
      }
      .barMode(BarMode.Scrollable)
      .barHeight(38)
      .layoutWeight(1)
      .onChange((index: number) => {
        this.markVisited(index);
      })
    }
    .width('92%')
    .height('68%')
    .position({ x: '4%', y: '16%' })
    .backgroundColor(Color.White)
    .borderRadius(12)
    .shadow({ radius: 16, color: '#33000000', offsetY: 4 })
    .clip(true)
  }
}

/**
 * 模块不可用时的占位。区分「没开」和「还没做」，避免使用者误以为工具坏了。
 */
@Component
struct PanelPlaceholder {
  @Prop title: string = '';
  @Prop modOn: boolean = true;

  build() {
    Column({ space: 6 }) {
      Text(`${this.title}模块`)
        .fontSize(14)
        .fontColor('#999999')
      Text(this.modOn ? '待实现' : '未开启：在 Prism.init 的 modules 里打开')
        .fontSize(11)
        .fontColor('#CCCCCC')
        .textAlign(TextAlign.Center)
        .padding({ left: 20, right: 20 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
