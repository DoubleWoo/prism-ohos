/**
 * 页面测试。一个按钮渲染 1200+ 节点的深嵌套树，另一个按钮同时抬高内存与 CPU，
 * 两个动作都能在 Prism 的视图与性能面板里看到可复现的劣化。
 */
import { taskpool } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';

const TREE_ROWS: number = 90;
const TREE_COLS: number = 14;
const ALLOC_MB: number = 64;
const BLOB_COUNT: number = 200000;
const CPU_TASKS: number = 2;
const CPU_BURST_MS: number = 30000;

/**
 * 纯计算任务，占住一个线程直到指定时长用完才自行退出。
 * 循环里混了开方与三角函数，避免被编译器优化掉。
 */
@Concurrent
function burnCpu(durationMs: number): number {
  const endAt: number = Date.now() + durationMs;
  let acc: number = 0;
  let i: number = 0;
  while (Date.now() < endAt) {
    for (let k = 0; k < 200000; k++) {
      acc += Math.sqrt((i + k) % 65536) + Math.sin((i + k) % 6283);
    }
    i = i + 200000;
  }
  return acc;
}

@Entry
@Component
struct PageTestPage {
  @State private showTree: boolean = false;
  @State private allocMb: number = 0;
  @State private cpuTasks: number = 0;

  private blocks: ArrayBuffer[] = [];
  private blobs: string[][] = [];
  private rows: number[] = [];
  private cols: number[] = [];
  private cpuTimer: number = -1;
  private cpuEndAt: number = 0;
  private readonly ROWS: number = TREE_ROWS;
  private readonly COLS: number = TREE_COLS;

  aboutToAppear(): void {
    for (let i = 0; i < this.ROWS; i++) {
      this.rows.push(i);
    }
    for (let j = 0; j < this.COLS; j++) {
      this.cols.push(j);
    }
  }

  aboutToDisappear(): void {
    this.stopCpuBurst();
    this.blocks = [];
    this.blobs = [];
  }

  /** 渲染深嵌套树，节点已预先生成，点击只切开关。 */
  private toggleTree(): void {
    this.showTree = !this.showTree;
  }

  /**
   * 一次点击做两件事：分配内存、起一轮 CPU 冲刺。
   */
  private pressure(): void {
    this.allocMemory();
    this.startCpuBurst();
    console.info(`[Sample] 压力测试：累计 ${this.allocMb}MB，已派发 ${this.cpuTasks} 个计算任务`);
  }

  /** 分配并填满一块缓冲区（不写入只是虚分配，内存不会真涨），再造一批字符串撑大 ArkTS 堆。 */
  private allocMemory(): void {
    const buf: ArrayBuffer = new ArrayBuffer(ALLOC_MB * 1024 * 1024);
    const view: Uint8Array = new Uint8Array(buf);
    view.fill(1);
    this.blocks.push(buf);

    const blob: string[] = [];
    for (let i = 0; i < BLOB_COUNT; i++) {
      blob.push(`pressure-${i}-payload-${i % 97}`);
    }
    this.blobs.push(blob);
    this.allocMb = this.allocMb + ALLOC_MB;
  }

  /**
   * 派几个按时间自停的计算任务占 CPU。任务自己到点就退出，
   * 不会在 TaskPool 队列里堆积，也不会把采样线程全部占满。
   */
  private startCpuBurst(): void {
    if (this.cpuTimer >= 0) {
      return;
    }
    this.cpuEndAt = Date.now() + CPU_BURST_MS;
    for (let k = 0; k < CPU_TASKS; k++) {
      const task: taskpool.Task = new taskpool.Task(burnCpu, CPU_BURST_MS);
      taskpool.execute(task).catch((e: BusinessError) => {
        console.error(`[Sample] 计算任务失败：${e.code} ${e.message}`);
      });
      this.cpuTasks = this.cpuTasks + 1;
    }
    this.cpuTimer = setInterval(() => {
      if (Date.now() >= this.cpuEndAt) {
        this.stopCpuBurst();
        console.info(`[Sample] CPU 冲刺结束，累计派发 ${this.cpuTasks} 个计算任务`);
      }
    }, 500);
  }

  private stopCpuBurst(): void {
    if (this.cpuTimer >= 0) {
      clearInterval(this.cpuTimer);
      this.cpuTimer = -1;
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('页面测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Blank()
        Button('返回')
          .type(ButtonType.Normal)
          .fontSize(12)
          .height(30)
          .backgroundColor('#EEEEEE')
          .fontColor('#333333')
          .onClick(() => {
            router.back();
          })
      }
      .width('100%')

      Button(this.showTree ? `收起深嵌套树（${this.ROWS * this.COLS} 节点）` : `渲染 ${this.ROWS * this.COLS} 节点深嵌套`)
        .width('92%')
        .onClick(() => {
          this.toggleTree();
        })

      Button('页面高资源使用')
        .width('92%')
        .backgroundColor('#E89B2C')
        .onClick(() => {
          this.pressure();
        })

      Text(`已分配缓冲 ${this.allocMb} MB · 已派发计算任务 ${this.cpuTasks} 个 · 每个任务占满一核 ${CPU_BURST_MS / 1000} 秒`)
        .fontSize(12)
        .fontColor('#888888')

      if (this.showTree) {
        Scroll() {
          Column() {
            ForEach(this.rows, (r: number) => {
              Row() {
                ForEach(this.cols, (c: number) => {
                  Text(`${r}-${c}`)
                    .fontSize(8)
                    .margin(1)
                    .backgroundColor('#F5F5F5')
                }, (c: number) => `${r}-${c}`)
              }
            }, (r: number) => r.toString())
          }
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
      } else {
        Blank()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Center)
  }
}