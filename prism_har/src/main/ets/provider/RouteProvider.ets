/**
 * 读取当前页面路由。只调 getRouter().getState()，不修改页面栈。
 */
import { UIContext } from '@kit.ArkUI';

/** 当前路由。depth 是页面栈深度，ok 为 false 表示没取到。 */
export interface RouteInfo {
  path: string;
  name: string;
  depth: number;
  ok: boolean;
}

const EMPTY: RouteInfo = { path: '', name: '', depth: 0, ok: false };

export class RouteProvider {
  /**
     * 取当前页面，把 path 与 name 拼成完整路径用于展示。
     * 任何异常都静默降级成空结果，不打日志也不影响宿主。
     */
  static current(ui: UIContext | null): RouteInfo {
    if (ui === null) {
      return EMPTY;
    }
    try {
      const st = ui.getRouter().getState();
      if (st === null || st === undefined) {
        return EMPTY;
      }
      const path: string = st.path ?? '';
      const name: string = st.name ?? '';
      const index: number = st.index ?? 0;
      if (path === '' && name === '') {
        return EMPTY;
      }
      let full: string = path;
      if (name !== '') {
        if (full === '') {
          full = name;
        } else if (full.endsWith('/')) {
          full = full + name;
        } else {
          full = full + '/' + name;
        }
      }
      return { path: full, name: name, depth: index, ok: true };
    } catch (e) {
      return EMPTY;
    }
  }

  /** 只取路径最后一段，用于标题栏这类窄位置。 */
  static short(path: string): string {
    if (path === '') {
      return '';
    }
    const i: number = path.lastIndexOf('/');
    return i >= 0 && i < path.length - 1 ? path.substring(i + 1) : path;
  }
}
