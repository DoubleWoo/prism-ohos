/**
 * 一条网络请求记录。请求头、响应头、请求体、响应体都做了截断，
 * 避免大响应或长连接把内存撑爆。
 */
export interface NetRecord {
  // 记录唯一标识
  id: string;
  timeText: string;
  // 请求发起时间戳，用于排序
  startedAt: number;
  url: string;
  method: string;
  statusCode: number;
  // 耗时（毫秒），从发起到响应体读完
  costMs: number;
  reqBytes: number;
  respBytes: number;
  contentType: string;
  // 失败原因，为空表示成功
  error: string;
  // 响应体预览，只保留文本类内容
  respPreview: string;
  // 响应体是否因超限被截断
  truncated: boolean;
  // 响应头，已转成可读文本
  respHeaders: string;
  // 请求头，已转成可读文本
  reqHeaders: string;
  // 请求体预览，只保留文本类内容
  reqPreview: string;
}

// 内存里最多保留 300 条，超出丢最旧的
export const MAX_NET_RECORDS: number = 300;
// 单个 body 最多保留 256KB 预览
export const MAX_BODY_PREVIEW: number = 256 * 1024;
// 超过 2MB 的 body 不再扫描内容类型，直接放弃预览
export const MAX_BODY_SCAN: number = 2 * 1024 * 1024;
// 单个头字段最多展示 2000 字符
export const MAX_HEADER_CHARS: number = 2000;

/**
 * 列表上显示的状态文案：有错误就显示「失败」，否则直接显示状态码。
 */
export function netStatusText(statusCode: number, error: string): string {
  if (error.length > 0) {
    return '失败';
  }
  return `${statusCode}`;
}
