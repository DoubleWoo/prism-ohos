/**
 * 把 native 侧送来的原始事件整理成面板用的 NetRecord。
 * 系统观测点在部分版本上给不到 URL，因此先用 request 阶段记下的临时队列做配对，
 * 配对不上再退回系统事件自带的字段。
 */
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  PrismNativeNetRecord,
  PrismNativeRequestRecord
} from 'libprism_net.so';
import { NetRecord, MAX_BODY_PREVIEW, MAX_BODY_SCAN, MAX_HEADER_CHARS } from '../model/NetRecord';
import { NetStore } from './NetStore';
import { Logger } from '../utils/Logger';
import { SafeRun } from '../utils/SafeRun';

/** 预览结果。bytes 是估算字节数，-1 表示超限未统计。 */
interface BodyPreview {
  text: string;
  bytes: number;
  truncated: boolean;
}

/** request 阶段的临时记录，等响应事件到达时按先入先出配对。 */
interface PendingRequest {
  url: string;
  method: string;
  startedAtMs: number;
  reqHeaders: string;
  reqPreview: string;
}

/** 临时队列最多存 32 条，防止请求异常时无限增长。 */
const PENDING_CAPACITY: number = 32;

export class PrismNetCapture {
  private static globalCount: number = 0;
  private static pending: PendingRequest[] = [];

  /** 清空临时队列与计数。 */
  static reset(): void {
    PrismNetCapture.pending = [];
    PrismNetCapture.globalCount = 0;
  }

  /** 记录请求阶段的信息，入队等待与响应配对。 */
  static recordRequest(raw: PrismNativeRequestRecord): void {
    SafeRun.run<boolean>('net.request.record', (): boolean => {
      const item: PendingRequest = {
        url: raw.url,
        method: raw.method.length > 0 ? raw.method : 'HTTP',
        startedAtMs: raw.startedAtMs,
        reqHeaders: PrismNetCapture.clampHeaders(raw.reqHeaders),
        reqPreview: PrismNetCapture.previewOf(raw.reqBody, true).text
      };
      PrismNetCapture.pending.push(item);
      if (PrismNetCapture.pending.length > PENDING_CAPACITY) {
        PrismNetCapture.pending.shift();
      }
      return true;
    }, false);
  }

  /**
     * 处理响应阶段事件。与临时队列配对成功就用请求阶段的 URL / method / 头，
     * 配不上就用系统事件自带字段，仍为空则显示提示文案。
     */
  static recordGlobal(raw: PrismNativeNetRecord): void {
    PrismNetCapture.globalCount++;
    if (PrismNetCapture.globalCount === 1 || PrismNetCapture.globalCount % 10 === 0) {
      Logger.info(`零侵入捕获第 ${PrismNetCapture.globalCount} 条：status=${raw.statusCode} ` +
        `resp=${raw.respBodyLength}B total=${Math.round(raw.totalFinishTiming)}ms`);
    } else if (raw.statusCode <= 0) {
      Logger.info(`零侵入捕获失败记录第 ${PrismNetCapture.globalCount} 条：status=${raw.statusCode}`);
    }
    const matched: PendingRequest | undefined = PrismNetCapture.pending.length > 0
      ? PrismNetCapture.pending.shift() : undefined;
    const url: string = matched !== undefined ? matched.url
      : (raw.url.length > 0 ? raw.url : '（系统未提供 URL）');
    const method: string = matched !== undefined ? matched.method
      : (raw.method.length > 0 ? raw.method : 'HTTP');
    const reqPreview: string = matched !== undefined ? matched.reqPreview
      : PrismNetCapture.previewOf(raw.reqBody, true).text;
    const startedAt: number = matched !== undefined ? matched.startedAtMs
      : Date.now() - Math.round(raw.totalFinishTiming);
    const costMs: number = matched !== undefined
      ? Math.max(0, Date.now() - matched.startedAtMs)
      : Math.max(0, Math.round(raw.totalFinishTiming));
    const contentType: string = PrismNetCapture.contentTypeFromHeaders(raw.respHeaders);
    const keepText: boolean = !PrismNetCapture.isBinaryContentType(contentType);
    const body: BodyPreview = PrismNetCapture.previewOf(raw.respBody, keepText);
    const respBytes: number = raw.respTruncated ? -1 :
      (raw.respBodyLength > 0 ? raw.respBodyLength : body.bytes);
    const reqHeaders: string = raw.reqHeaders.length > 0 ? PrismNetCapture.clampHeaders(raw.reqHeaders)
      : (matched !== undefined ? matched.reqHeaders : '');
    const rec: NetRecord = {
      id: NetStore.nextId(),
      timeText: PrismNetCapture.timeText(),
      startedAt: startedAt,
      url: url,
      method: method,
      statusCode: raw.statusCode,
      costMs: costMs,
      reqBytes: 0,
      respBytes: respBytes,
      contentType: contentType,
      error: raw.statusCode <= 0 ? '请求失败（DNS/连接/超时等；系统未提供错误详情）' : '',
      respPreview: body.text,
      truncated: body.truncated || raw.respTruncated,
      respHeaders: PrismNetCapture.clampHeaders(raw.respHeaders),
      reqHeaders: reqHeaders,
      reqPreview: reqPreview
    };
    NetStore.append(rec);
  }

  /** 处理 createHttp 包装返回的成功响应。 */
  static recordFromPatch(url: string, method: string, startedAtMs: number,
    reqHeaders: string, resp: http.HttpResponse): void {
    const reqBody: BodyPreview = { text: '', bytes: 0, truncated: false };
    SafeRun.run<boolean>('net.patch.record', (): boolean => {
      PrismNetCapture.recordCompat(url, method, reqHeaders, resp, startedAtMs, reqBody);
      return true;
    }, false);
  }

  /** 处理 createHttp 包装的失败结果。 */
  static recordPatchError(url: string, method: string, startedAtMs: number,
    reqHeaders: string, e: Object): void {
    const reqBody: BodyPreview = { text: '', bytes: 0, truncated: false };
    SafeRun.run<boolean>('net.patch.recordError', (): boolean => {
      PrismNetCapture.recordErrorCompat(url, method, reqHeaders, e, startedAtMs, reqBody);
      return true;
    }, false);
  }

  /** 成功响应的统一转换。 */
  private static recordCompat(url: string, method: string, reqHeaders: string,
    resp: http.HttpResponse, t0: number, reqBody: BodyPreview): void {
    const headers: string = PrismNetCapture.headersText(resp.header);
    const contentType: string = PrismNetCapture.contentTypeOf(resp.header);
    const keepText: boolean = !PrismNetCapture.isBinaryContentType(contentType);
    const body: BodyPreview = PrismNetCapture.previewOf(resp.result, keepText);
    const rec: NetRecord = {
      id: NetStore.nextId(),
      timeText: PrismNetCapture.timeText(),
      startedAt: t0,
      url: url,
      method: method,
      statusCode: resp.responseCode as number,
      costMs: Date.now() - t0,
      reqBytes: reqBody.bytes,
      respBytes: body.bytes,
      contentType: contentType,
      error: '',
      respPreview: body.text,
      truncated: body.truncated,
      respHeaders: headers,
      reqHeaders: PrismNetCapture.clampHeaders(reqHeaders),
      reqPreview: reqBody.text
    };
    NetStore.append(rec);
  }

  /** 失败响应的统一转换：状态码记 0，错误信息进 error 字段。 */
  private static recordErrorCompat(url: string, method: string, reqHeaders: string,
    e: Object, t0: number, reqBody: BodyPreview): void {
    let msg: string = '';
    const be: BusinessError = e as BusinessError;
    if (be !== undefined && be !== null && be.message !== undefined) {
      msg = `${be.code} ${be.message}`;
    } else {
      msg = `${e}`;
    }
    const rec: NetRecord = {
      id: NetStore.nextId(),
      timeText: PrismNetCapture.timeText(),
      startedAt: t0,
      url: url,
      method: method,
      statusCode: 0,
      costMs: Date.now() - t0,
      reqBytes: reqBody.bytes,
      respBytes: 0,
      contentType: '',
      error: msg,
      respPreview: '',
      truncated: false,
      respHeaders: '',
      reqHeaders: PrismNetCapture.clampHeaders(reqHeaders),
      reqPreview: reqBody.text
    };
    Logger.warn(`请求失败 ${method} ${url}：${msg}`);
    NetStore.append(rec);
  }

  /** 从「一行一个头」的文本里找 Content-Type。 */
  private static contentTypeFromHeaders(text: string): string {
    if (text.length === 0) {
      return '';
    }
    const lines: string[] = text.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      const pos: number = line.indexOf(':');
      if (pos > 0 && line.substring(0, pos).trim().toLowerCase() === 'content-type') {
        return line.substring(pos + 1).trim();
      }
    }
    return '';
  }

  /** 命中这些关键字的响应按二进制处理，只记字节数不存内容。 */
  private static readonly BINARY_TYPE_KEYS: string[] = [
    'image/', 'audio/', 'video/', 'font/',
    'application/octet-stream', 'application/pdf', 'application/zip',
    'application/gzip', 'application/x-gzip', 'application/protobuf',
    'application/x-protobuf', 'application/grpc', 'multipart/form-data',
    'application/vnd.', 'application/wasm'
  ];

  private static isBinaryContentType(ct: string): boolean {
    const lower: string = ct.toLowerCase();
    for (let i = 0; i < PrismNetCapture.BINARY_TYPE_KEYS.length; i++) {
      if (lower.indexOf(PrismNetCapture.BINARY_TYPE_KEYS[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  /**
     * 把各种形态的 body 统一成预览。字符串走 UTF-8 扫描，ArrayBuffer 只记长度，
     * 对象先序列化成 JSON。
     */
  private static previewOf(data: string | Object | ArrayBuffer | undefined,
    keepText: boolean): BodyPreview {
    if (data === undefined || data === null) {
      return { text: '', bytes: 0, truncated: false };
    }
    if (typeof data === 'string') {
      return PrismNetCapture.scanUtf8(data as string, keepText);
    }
    if (data instanceof ArrayBuffer) {
      return { text: '', bytes: (data as ArrayBuffer).byteLength, truncated: false };
    }
    try {
      return PrismNetCapture.scanUtf8(JSON.stringify(data), keepText);
    } catch (e) {
      return { text: '', bytes: -1, truncated: false };
    }
  }

  /**
     * 按 UTF-8 规则估算字符串字节数，同时找出 256KB 的截断点。
     * 不用 length 直接当字节数，是因为 length 是 UTF-16 码元数，中文会被算少一半。
     */
  private static scanUtf8(s: string, keepText: boolean): BodyPreview {
    const n: number = s.length;
    let bytes: number = 0;
    let i: number = 0;
    let cutAt: number = n;
    let truncated: boolean = false;
    while (i < n) {
      const code: number = s.charCodeAt(i);
      let step: number = 1;
      let charBytes: number = 1;
      if (code >= 0xD800 && code <= 0xDBFF && i + 1 < n) {
        const low: number = s.charCodeAt(i + 1);
        if (low >= 0xDC00 && low <= 0xDFFF) {
          step = 2;
          charBytes = 4;
        }
      } else if (code >= 0x0800) {
        charBytes = 3;
      } else if (code >= 0x0080) {
        charBytes = 2;
      }
      if (!truncated && bytes + charBytes > MAX_BODY_PREVIEW) {
        cutAt = i;
        truncated = true;
      }
      if (bytes + charBytes > MAX_BODY_SCAN) {
        return { text: keepText ? s.substring(0, cutAt) : '', bytes: -1, truncated: true };
      }
      bytes += charBytes;
      i += step;
    }
    return { text: keepText ? s.substring(0, cutAt) : '', bytes: bytes, truncated: truncated };
  }

  /** 把响应头对象转成文本并截断。 */
  private static headersText(header: Object | undefined): string {
    if (header === undefined || header === null) {
      return '';
    }
    try {
      const all: string = JSON.stringify(header);
      if (all.length > MAX_HEADER_CHARS) {
        return `${all.substring(0, MAX_HEADER_CHARS)}…`;
      }
      return all;
    } catch (e) {
      return '';
    }
  }

  /** 规范化头文本：收紧冒号后的空格，逐行保留，整体截断。 */
  private static clampHeaders(text: string): string {
    if (text.length === 0) {
      return '';
    }
    const lines: string[] = text.split('\n');
    const out: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      if (line.length === 0) {
        continue;
      }
      const pos: number = line.indexOf(':');
      if (pos > 0) {
        out.push(`${line.substring(0, pos)}: ${line.substring(pos + 1).trim()}`);
      } else {
        out.push(line);
      }
    }
    const joined: string = out.join('\n');
    if (joined.length <= MAX_HEADER_CHARS) {
      return joined;
    }
    return `${joined.substring(0, MAX_HEADER_CHARS)}…`;
  }

  /** 从响应头对象里取 Content-Type，键名大小写不敏感。 */
  private static contentTypeOf(header: Object | undefined): string {
    if (header === undefined || header === null) {
      return '';
    }
    try {
      const rec: Record<string, Object> = header as Record<string, Object>;
      const keys: string[] = Object.keys(rec);
      for (let i = 0; i < keys.length; i++) {
        if (keys[i].toLowerCase() === 'content-type') {
          const v: Object = rec[keys[i]];
          return v === undefined || v === null ? '' : String(v);
        }
      }
    } catch (e) {
      return '';
    }
    return '';
  }

  /** 当前时刻的 时:分:秒。 */
  private static timeText(): string {
    const d: Date = new Date();
    const p2 = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    return `${p2(d.getHours())}:${p2(d.getMinutes())}:${p2(d.getSeconds())}`;
  }
}
