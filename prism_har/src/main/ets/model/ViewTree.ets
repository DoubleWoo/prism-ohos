/**
 * 视图模块的节点模型与遍历上限。
 * 页面树可能有上万个节点，必须限制深度、单节点子数和总数，否则采集本身就会拖垮宿主。
 */
// 单个节点最多展开 60 个子节点
export const MAX_CHILDREN: number = 60;
// 最多向下遍历 30 层
export const MAX_DEPTH: number = 30;
// 整棵树最多采集 1000 个节点
export const MAX_TOTAL_NODES: number = 1000;
// 单个页面最多 500 个节点，多页面时按此上限分配
export const MAX_FRAME_NODES: number = 500;

/** 节点矩形，单位 px，原点含状态栏。 */
export interface RectBox {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
}

/** 矩形宽高。x2/y2 是右下角，可能小于 x1/y1（负尺寸节点），此处不做归一化。 */
export function rectWidth(b: RectBox): number {
  return b.x2 - b.x1;
}

export function rectHeight(b: RectBox): number {
  return b.y2 - b.y1;
}

/**
 * 把 $rect 字符串（形如 "[0,0][1080,2340]"）解析成数值矩形。
 * 取不到 4 个数字就返回 null，界面按「无位置信息」处理。
 */
export function parseRect(s: string): RectBox | null {
  if (s.length === 0) {
    return null;
  }
  const nums: number[] = [];
  const re: RegExp = /-?\d+(?:\.\d+)?/g;
  let m: RegExpExecArray | null = re.exec(s);
  while (m !== null && nums.length < 4) {
    nums.push(Number(m[0]));
    m = re.exec(s);
  }
  if (nums.length < 4) {
    return null;
  }
  return { x1: nums[0], y1: nums[1], x2: nums[2], y2: nums[3] };
}

/** 一个视图节点。content 是节点文本（按钮标题等），oversize 表示子节点被截断。 */
export interface ViewNode {
  type: string;
  id: string;
  content: string;
  depth: number;
  childCount: number;
  rect: string;
  box: RectBox | null;
  oversize: boolean;
  children: ViewNode[];
}

/** 遍历统计：总节点数、最大深度、单节点最大子数、总耗时。 */
export interface ViewStats {
  total: number;
  maxDepth: number;
  maxChildren: number;
  elapsedMs: number;
}

/** 一次采集结果。error 非空表示采集失败，此时 roots 可能为空。 */
export interface ViewResult {
  stats: ViewStats;
  roots: ViewNode[];
  error: string;
}

/** 空统计，采集失败或尚未采集时占位。 */
export function emptyStats(): ViewStats {
  return { total: 0, maxDepth: 0, maxChildren: 0, elapsedMs: 0 };
}
