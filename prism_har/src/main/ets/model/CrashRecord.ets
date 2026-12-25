/**
 * 一条崩溃 / 异常记录。字段全部是字符串或数字，便于直接序列化成 JSON 数组落盘。
 */
export interface CrashRecord {
  // 记录唯一标识
  id: string;
  // 发生时间（秒级），用于排序
  timeSec: number;
  // 已格式化的时间，仅用于展示
  timeText: string;
  // 触发记录的事件名，如 Ability 生命周期异常
  eventName: string;
  // 异常分类：JS 崩溃 / native 崩溃 / 未捕获的 Promise
  crashType: string;
  // 错误名，通常是异常构造器名
  errorName: string;
  // 错误消息原文
  message: string;
  // 调用栈原文
  stack: string;
  // 出错所在线程
  threadName: string;
  // 崩溃时应用处于前台还是后台
  foreground: string;
  // 关联的 faultlog 路径，为空表示系统没有给出
  logPath: string;
}

// 最多保留 50 条，超出后丢最旧的，防止无限增长占空间
export const MAX_CRASH_RECORDS: number = 50;
