/**
 * 性能面板的数据快照。一次采样把帧率、卡顿、内存、CPU 全部算好，
 * 界面只负责展示，不在渲染路径上做计算。
 */
/** 采样结果。按两组排列：帧相关、内存与 CPU。 */
export interface PerfSnapshot {
  running: boolean;
  // 统计窗口内的平均帧率
  fps: number;
  frameCount: number;
  // 窗口内最慢的一帧耗时
  worstFrameMs: number;
  // 窗口内超过卡顿阈值的帧数
  hitchCount: number;
  // 卡顿率（百分比）：卡顿帧数 ÷ 总帧数
  jankRate: number;
  // 每秒卡顿时长（毫秒/秒）：把各卡顿帧的超时部分累加，再摊到每秒
  jankMsPerS: number;
  // 掉帧数：按帧预算折算，一帧超时多少倍就记多少帧
  droppedFrames: number;
  // 最长连续掉帧次数，反映「卡住一下」的严重程度
  maxConsecutiveDropped: number;
  // 当前设备的帧预算，60Hz 设备为 16.7ms
  baseFrameMs: number;
  // 本次统计的时间窗口长度
  windowMs: number;

  // 进程总内存 PSS，含共享库按比例分摊的部分
  pssMb: number;
  // 私有脏内存：本进程独占且已被写入的物理页，最接近「真实占用」的口径
  privateDirtyMb: number;
  // GPU 显存占用
  gpuMb: number;
  // 进程 CPU 占用率（百分比）
  cpuPercent: number;
  // 取一次内存快照本身的耗时
  snapCostMs: number;
  snapTime: string;

  // UI 线程是否被长任务阻塞（阻塞期间采不到帧数据）
  uiPaused: boolean;
  // 窗口内 UI 线程长阻塞次数
  longPauseCount: number;
  // 窗口内 UI 线程累计阻塞时长
  longPauseMs: number;
  // 内存曲线，最多 SERIES_MAX 个点
  memSeries: number[];
  // CPU 曲线，最多 SERIES_MAX 个点
  cpuSeries: number[];
}

// 曲线最多保留 60 个点
export const SERIES_MAX: number = 60;

// 单帧耗时超过帧预算 1.7 倍即记为卡顿
export const HITCH_FACTOR: number = 1.7;
// 拿不到设备刷新率时按 60Hz 计算
export const DEFAULT_FRAME_BUDGET_MS: number = 16.7;
// 两帧间隔超过 1 秒视为界面静止，不计入帧统计
export const IDLE_GAP_MS: number = 1000;
// 取帧间隔众数时的分桶精度（毫秒）
export const MODE_BUCKET_MS: number = 1;
// 参与统计的最近帧数
export const FRAME_WINDOW: number = 150;
