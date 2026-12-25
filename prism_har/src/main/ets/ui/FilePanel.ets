/**
 * 文件面板。浏览沙箱目录、预览文本文件。只读，不提供删除和导出。
 */
import { FileNode, FileListing, FilePreview } from '../model/FileTree';
import { FileProvider } from '../provider/FileProvider';
import { PrismState } from '../core/PrismState';

/**
 * 文件面板。curPath 为空表示停在根视图（展示五个沙箱入口），
 * 非空时展示该目录下的内容。
 */
@Component
export struct FilePanel {
  @State curPath: string = '';
  @State nodes: FileNode[] = [];
  @State truncated: boolean = false;
  @State listError: string = '';
  @State loading: boolean = false;

  @State previewOn: boolean = false;
  @State previewName: string = '';
  @State previewText: string = '';
  @State previewNote: string = '';

  aboutToAppear(): void {
    this.loadRoots();
  }

  /** 回到根目录视图。 */
  private loadRoots(): void {
    this.curPath = '';
    this.nodes = FileProvider.roots(PrismState.context);
    this.truncated = false;
    this.listError = '';
  }

  /** 进入目录并刷新列表。 */
  private enter(path: string): void {
    this.loading = true;
    const res: FileListing = FileProvider.list(path);
    this.curPath = path;
    this.nodes = res.nodes;
    this.truncated = res.truncated;
    this.listError = res.error;
    this.loading = false;
  }

  /**
     * 返回上一级。当前就在某个根目录时直接回根视图，否则截掉路径最后一段。
     */
  private up(): void {
    if (this.curPath === '') {
      return;
    }
    const ctx = PrismState.context;
    if (ctx !== null) {
      const roots: FileNode[] = FileProvider.roots(ctx);
      for (let i = 0; i < roots.length; i++) {
        if (roots[i].path === this.curPath) {
          this.loadRoots();
          return;
        }
      }
    }
    const i: number = this.curPath.lastIndexOf('/');
    if (i <= 0) {
      this.loadRoots();
      return;
    }
    this.enter(this.curPath.substring(0, i));
  }

  /** 打开文本预览，并按结果给出截断或错误提示。 */
  private openPreview(node: FileNode): void {
    const p: FilePreview = FileProvider.preview(node.path, node.name);
    this.previewName = node.name;
    this.previewText = p.text;
    if (p.error !== '') {
      this.previewNote = p.error;
    } else if (p.truncated) {
      this.previewNote = `文件共 ${node.sizeText}，仅渲染前 256KB`;
    } else {
      this.previewNote = '';
    }
    this.previewOn = true;
  }

  build() {
    Column() {
      if (this.previewOn) {
        this.PreviewView()
      } else {
        this.BrowseView()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 目录浏览视图：顶部是上级按钮与当前目录名，下面是条目列表。 */
  @Builder
  BrowseView() {
    Column() {
      Row({ space: 6 }) {
        Button('↑ 上级')
          .type(ButtonType.Normal)
          .height(26)
          .fontSize(10)
          .fontColor(this.curPath === '' ? '#CCCCCC' : '#4A90D9')
          .backgroundColor('#F2F2F2')
          .borderRadius(6)
          .padding({ left: 8, right: 8 })
          .enabled(this.curPath !== '')
          .onClick(() => {
            this.up();
          })

        Text(this.curPath === '' ? '沙箱根目录' : FileProvider.baseName(this.curPath))
          .fontSize(10)
          .fontColor('#666666')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text('刷新')
          .fontSize(11)
          .fontColor('#4A90D9')
          .padding({ left: 6, right: 8, top: 6, bottom: 6 })
          .onClick(() => {
            if (this.curPath === '') {
              this.loadRoots();
            } else {
              this.enter(this.curPath);
            }
          })
      }
      .width('100%')
      .padding({ left: 8, right: 4, top: 8, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      if (this.nodes.length === 0) {
        Column({ space: 6 }) {
          Text(this.listError === '' ? '空目录' : this.listError)
            .fontSize(12)
            .fontColor('#999999')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.nodes, (node: FileNode) => {
            ListItem() {
              Row({ space: 6 }) {
                Text(node.isDir ? '▸' : '·')
                  .fontSize(11)
                  .fontColor(node.isDir ? '#4A90D9' : '#CCCCCC')
                  .width(10)

                Column({ space: 1 }) {
                  Text(node.name)
                    .fontSize(11)
                    .fontColor(node.isDir ? '#333333' : '#555555')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                    .textAlign(TextAlign.Start)
                  if (node.mtimeText !== '') {
                    Text(node.mtimeText)
                      .fontSize(8)
                      .fontColor('#C0C0C0')
                      .width('100%')
                      .textAlign(TextAlign.Start)
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text(node.sizeText)
                  .fontSize(9)
                  .fontColor('#AAAAAA')
              }
              .width('100%')
              .padding({ left: 8, right: 10, top: 7, bottom: 7 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                if (node.isDir) {
                  this.enter(node.path);
                } else if (FileProvider.isTextFile(node.name)) {
                  this.openPreview(node);
                } else {
                  this.previewName = node.name;
                  this.previewText = '';
                  this.previewNote = `非文本文件（${node.sizeText}），仅显示元信息`;
                  this.previewOn = true;
                }
              })
            }
          }, (node: FileNode) => node.path)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 0.5, color: '#F7F7F7' })
        .scrollBar(BarState.Auto)

        if (this.truncated) {
          Text('条目过多，仅显示前 300 项')
            .fontSize(9)
            .fontColor('#CCCCCC')
            .width('100%')
            .padding({ left: 10, top: 6, bottom: 6 })
        }
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 预览视图：顶部返回按钮与文件名，下面是内容；非文本或出错时显示提示条。 */
  @Builder
  PreviewView() {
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
            this.previewOn = false;
          })
        Text(this.previewName)
          .fontSize(10)
          .fontColor('#666666')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 8, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      Divider().color('#EEEEEE')

      if (this.previewNote !== '') {
        Text(this.previewNote)
          .fontSize(9)
          .fontColor('#E64545')
          .width('100%')
          .textAlign(TextAlign.Start)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#FFF6F6')
      }

      if (this.previewText === '') {
        Column() {
          Text('无可显示内容')
            .fontSize(11)
            .fontColor('#CCCCCC')
            .textAlign(TextAlign.Center)
            .padding(16)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            Text(this.previewText)
              .fontSize(10)
              .fontColor('#333333')
              .lineHeight(15)
              .width('100%')
              .textAlign(TextAlign.Start)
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
    }
    .width('100%')
    .height('100%')
  }
}
