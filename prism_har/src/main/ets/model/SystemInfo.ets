/**
 * 系统 tab 的展示模型：设备与应用是 label/value 行，权限单独一张表。
 */
/** 一行信息。level 用于给值着色（0 普通 / 1 提示 / 2 警示）。 */
export interface SysRow {
  label: string;
  value: string;
  level: number;
}

/** 一条权限。sensitive 标记用户可见的敏感权限，界面上会额外提示。 */
export interface PermRow {
  name: string;
  granted: boolean;
  sensitive: boolean;
}

/** 一次采集的完整结果，分设备 / 应用 / 权限三段。 */
export interface SystemSnapshot {
  device: SysRow[];
  app: SysRow[];
  perms: PermRow[];
}

/** 系统 tab 的三个子视图，数值即 tab 索引。 */
export enum SysSection {
  Device = 0,
  App = 1,
  Perms = 2
}
