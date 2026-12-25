/**
 * 组件树采集。优先用 UIContext 的 filtered inspector tree（可指定要哪些属性），
 * 不可用时回退到全局 getInspectorTree。整棵树会剔掉 Prism 自己的浮层节点，
 * 否则面板会把自身也采进视图树里。
 */
import { UIContext } from '@kit.ArkUI';
import {
  ViewNode,
  ViewResult,
  ViewStats,
  RectBox,
  MAX_CHILDREN,
  MAX_DEPTH,
  rectWidth,
  rectHeight,
  parseRect
} from '../model/ViewTree';
import { Logger } from '../utils/Logger';

/** 原始节点里只关心的两个属性，其余不取以减少数据量。 */
interface RawAttrs {
  id?: string;
  content?: string;
}

/** 原始节点结构，字段名都以 $ 开头。 */
interface RawNode {
  $type?: string;
  $rect?: string;
  $attrs?: RawAttrs;
  $children?: RawNode[];
}

/** 点选结果：命中的节点 + 从根到该节点的类型链。 */
export interface HitResult {
  node: ViewNode;
  path: string;
}

/** 转换时的硬深度上限，防止异常数据把递归压爆栈。 */
const MAX_SCAN_DEPTH: number = 64;

export class ViewProvider {
  /** 上一次采集结果。点选模式直接查它，不必重新采一遍。 */
  private static cached: ViewResult | null = null;

  /** 取上次采集结果，没有则为 null。 */
  static last(): ViewResult | null {
    return ViewProvider.cached;
  }

  /** 清掉缓存。 */
  static clearCache(): void {
    ViewProvider.cached = null;
  }

  /** 采一次，成功则顺手缓存。 */
  static collect(ui: UIContext | null): ViewResult {
    const r: ViewResult = ViewProvider.doCollect(ui);
    if (r.error === '') {
      ViewProvider.cached = r;
    }
    return r;
  }

  /**
     * 先试带属性过滤的接口，失败或结果为空再退回全局接口。
     * 两条路都失败才返回错误，错误信息直接显示在面板上。
     */
  private static doCollect(ui: UIContext | null): ViewResult {
    const start: number = Date.now();

    let json: string = '';
    try {
      if (ui !== null) {
        json = ui.getFilteredInspectorTree(['id', 'content']);
      }
    } catch (e) {
      Logger.error('getFilteredInspectorTree 失败，尝试全局接口', e);
    }

    if (json !== '') {
      const r: ViewResult | null = ViewProvider.parseJson(json, start);
      if (r !== null) {
        return r;
      }
    }

    try {
      const tree: Object = getInspectorTree();
      const stats: ViewStats = { total: 0, maxDepth: 0, maxChildren: 0, elapsedMs: 0 };
      const roots: ViewNode[] = [];
      let raws: RawNode[] = [];
      if (Array.isArray(tree)) {
        raws = tree as RawNode[];
      } else {
        raws = [tree as RawNode];
      }
      for (let i = 0; i < raws.length; i++) {
        const n: ViewNode | null = ViewProvider.convert(raws[i], 0, stats);
        if (n !== null) {
          roots.push(n);
        }
      }
      stats.elapsedMs = Date.now() - start;
      Logger.info(`视图采集(回退)：节点 ${stats.total}，深度 ${stats.maxDepth}，耗时 ${stats.elapsedMs}ms`);
      return { stats: stats, roots: roots, error: '' };
    } catch (e) {
      Logger.error('getInspectorTree 回退失败', e);
      return ViewProvider.errorResult('组件树获取失败', start);
    }
  }

  /**
     * 按坐标找最可能的节点：在包含该点的所有节点里取面积最小的，
     * 面积相同则取更深的一层，符合「点到了最上层小控件」的直觉。
     */
  static hitTest(px: number, py: number, ui: UIContext | null): HitResult | null {
    let r: ViewResult | null = ViewProvider.cached;
    if (r === null) {
      r = ViewProvider.collect(ui);
    }
    if (r.error !== '' || r.roots.length === 0) {
      return null;
    }
    const hits: HitResult[] = [];
    for (let i = 0; i < r.roots.length; i++) {
      ViewProvider.scanHits(r.roots[i], px, py, '', hits);
    }
    if (hits.length === 0) {
      return null;
    }
    let best: HitResult = hits[0];
    let bestArea: number = ViewProvider.areaOf(best.node);
    for (let i = 1; i < hits.length; i++) {
      const a: number = ViewProvider.areaOf(hits[i].node);
      if (a < bestArea || (a === bestArea && hits[i].node.depth > best.node.depth)) {
        best = hits[i];
        bestArea = a;
      }
    }
    return best;
  }

  /** 节点面积。没有位置信息的返回最大值，排序时永远排最后。 */
  private static areaOf(n: ViewNode): number {
    const b: RectBox | null = n.box;
    if (b === null) {
      return Number.MAX_SAFE_INTEGER;
    }
    return rectWidth(b) * rectHeight(b);
  }

  /** 递归收集包含该点的所有节点，同时拼出类型链。 */
  private static scanHits(n: ViewNode, px: number, py: number, chain: string, out: HitResult[]): void {
    const path: string = chain === '' ? n.type : chain + ' > ' + n.type;
    const b: RectBox | null = n.box;
    if (b !== null && px >= b.x1 && px <= b.x2 && py >= b.y1 && py <= b.y2) {
      out.push({ node: n, path: path });
    }
    for (let i = 0; i < n.children.length; i++) {
      ViewProvider.scanHits(n.children[i], px, py, path, out);
    }
  }

  /** 解析采集到的 JSON 并转换。解析失败返回 null，交给上层走回退。 */
  private static parseJson(json: string, start: number): ViewResult | null {
    try {
      const parsed: Object = JSON.parse(json);
      let raws: RawNode[] = [];
      if (Array.isArray(parsed)) {
        raws = parsed as RawNode[];
      } else {
        raws = [parsed as RawNode];
      }
      const stats: ViewStats = { total: 0, maxDepth: 0, maxChildren: 0, elapsedMs: 0 };
      const roots: ViewNode[] = [];
      for (let i = 0; i < raws.length; i++) {
        const n: ViewNode | null = ViewProvider.convert(raws[i], 0, stats);
        if (n !== null) {
          roots.push(n);
        }
      }
      stats.elapsedMs = Date.now() - start;
      Logger.info(`视图采集：节点 ${stats.total}，深度 ${stats.maxDepth}，耗时 ${stats.elapsedMs}ms，JSON ${json.length} 字符`);
      return { stats: stats, roots: roots, error: '' };
    } catch (e) {
      Logger.error('组件树 JSON 解析失败', e);
      return null;
    }
  }

  /**
     * 把原始节点转成展示节点。顺带过滤 Prism 自己的浮层——
     * 整棵 overlay 只要含有 Prism 节点就整枝丢弃，避免把面板自身采进来。
     */
  private static convert(raw: RawNode, depth: number, stats: ViewStats): ViewNode | null {
    if (raw === null || raw === undefined || depth > MAX_SCAN_DEPTH) {
      return null;
    }
    const type: string = raw.$type ?? 'Unknown';
    const attrs: RawAttrs | undefined = raw.$attrs;
    const id: string = attrs?.id ?? '';
    const kids: RawNode[] = raw.$children ?? [];

    if (type === 'overlay' && ViewProvider.containsSelf(raw, depth)) {
      return null;
    }
    if (ViewProvider.isSelfNode(type, id)) {
      return null;
    }

    const content: string = attrs?.content ?? '';
    stats.total = stats.total + 1;
    if (depth > stats.maxDepth) {
      stats.maxDepth = depth;
    }
    if (kids.length > stats.maxChildren) {
      stats.maxChildren = kids.length;
    }

    const children: ViewNode[] = [];
    for (let i = 0; i < kids.length; i++) {
      const c: ViewNode | null = ViewProvider.convert(kids[i], depth + 1, stats);
      if (c !== null) {
        children.push(c);
      }
    }

    const rectText: string = raw.$rect ?? '';
    const node: ViewNode = {
      type: type,
      id: id,
      content: content.length > 24 ? content.substring(0, 24) + '…' : content,
      depth: depth,
      childCount: kids.length,
      rect: rectText,
      box: parseRect(rectText),
      oversize: kids.length > MAX_CHILDREN || depth >= MAX_DEPTH,
      children: children
    };
    return node;
  }

  /** 判断这棵子树里是否含有 Prism 自己的节点。 */
  private static containsSelf(raw: RawNode, depth: number): boolean {
    if (raw === null || raw === undefined || depth > MAX_SCAN_DEPTH) {
      return false;
    }
    const type: string = raw.$type ?? '';
    const id: string = raw.$attrs?.id ?? '';
    if (ViewProvider.isSelfNode(type, id)) {
      return true;
    }
    const kids: RawNode[] = raw.$children ?? [];
    for (let i = 0; i < kids.length; i++) {
      if (ViewProvider.containsSelf(kids[i], depth + 1)) {
        return true;
      }
    }
    return false;
  }

  /** 判断单个节点是否属于 Prism：靠 id 前缀和几个固定的组件类型名。 */
  private static isSelfNode(type: string, id: string): boolean {
    return id.startsWith('prism_') || type === 'FloatPanelHost' || type === 'FloatPanel' ||
      type === 'ViewPanel' || type === 'GridOverlay' || type === 'SelectOverlay';
  }

  /** 构造一个带错误信息的结果。 */
  private static errorResult(msg: string, start: number): ViewResult {
    const stats: ViewStats = { total: 0, maxDepth: 0, maxChildren: 0, elapsedMs: Date.now() - start };
    const roots: ViewNode[] = [];
    return { stats: stats, roots: roots, error: msg };
  }
}
