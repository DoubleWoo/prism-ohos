/**
 * 系统信息面板。三段切换（设备 / 应用 / 权限），进入时采一次，之后靠手动刷新。
 */
import { SysRow, PermRow, SystemSnapshot, SysSection } from '../model/SystemInfo';
import { SystemProvider } from '../provider/SystemProvider';
import { PrismState } from '../core/PrismState';

/**
 * 系统面板。设备与应用共用一套 label/value 列表，权限单独一张表，
 * 因为权限还要额外标出敏感性与授予状态。
 */
@Component
export struct SystemPanel {
  @State section: number = SysSection.Device;
  @State device: SysRow[] = [];
  @State app: SysRow[] = [];
  @State perms: PermRow[] = [];

  aboutToAppear(): void {
    this.load();
  }

  /** 采一次并刷新三段数据。 */
  private load(): void {
    const snap: SystemSnapshot = SystemProvider.collect(PrismState.context);
    this.device = snap.device;
    this.app = snap.app;
    this.perms = snap.perms;
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        this.Chip('设备', SysSection.Device)
        this.Chip('应用', SysSection.App)
        this.Chip('权限', SysSection.Perms)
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

      if (this.section === SysSection.Perms) {
        this.PermList()
      } else {
        this.KvList()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 段切换按钮，选中态高亮。 */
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
      })
  }

  /** 当前段要展示的行。权限走独立视图，所以这里只区分设备与应用。 */
  private rows(): SysRow[] {
    if (this.section === SysSection.App) {
      return this.app;
    }
    return this.device;
  }

  /** label/value 列表。值为警示级别时用红色。 */
  @Builder
  KvList() {
    if (this.rows().length === 0) {
      Column() {
        Text('暂无数据')
          .fontSize(12)
          .fontColor('#999999')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else {
      List() {
        ForEach(this.rows(), (row: SysRow) => {
          ListItem() {
            Column({ space: 2 }) {
              Text(row.label)
                .fontSize(9)
                .fontColor('#AAAAAA')
                .width('100%')
                .textAlign(TextAlign.Start)
              Text(row.value)
                .fontSize(11)
                .fontColor(row.level === 1 ? '#E64545' : '#333333')
                .width('100%')
                .textAlign(TextAlign.Start)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .alignItems(HorizontalAlign.Start)
          }
        }, (row: SysRow) => row.label)
      }
      .width('100%')
      .layoutWeight(1)
      .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
      .scrollBar(BarState.Auto)
    }
  }

  /** 权限列表。敏感权限额外提示需要隐私声明。 */
  @Builder
  PermList() {
    if (this.perms.length === 0) {
      Column({ space: 6 }) {
        Text('未申请任何权限')
          .fontSize(12)
          .fontColor('#999999')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else {
      List() {
        ForEach(this.perms, (p: PermRow) => {
          ListItem() {
            Row({ space: 6 }) {
              Column({ space: 2 }) {
                Text(p.name)
                  .fontSize(10)
                  .fontColor('#333333')
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .maxLines(2)
                if (p.sensitive) {
                  Text('敏感权限 · 需隐私声明说明')
                    .fontSize(8)
                    .fontColor('#E64545')
                    .width('100%')
                    .textAlign(TextAlign.Start)
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(p.granted ? '已授权' : '未授权')
                .fontSize(8)
                .fontColor(p.granted ? '#2FA84F' : '#AAAAAA')
                .backgroundColor(p.granted ? '#EAF7EE' : '#F5F5F5')
                .borderRadius(4)
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .alignItems(VerticalAlign.Center)
          }
        }, (p: PermRow) => p.name)
      }
      .width('100%')
      .layoutWeight(1)
      .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
      .scrollBar(BarState.Auto)
    }
  }
}
