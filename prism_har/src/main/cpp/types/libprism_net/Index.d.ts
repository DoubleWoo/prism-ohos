export interface PrismNativeNetRecord {
  kind: 'response';
  url: string;
  method: string;
  reqHeaders: string;
  reqBody: string;
  reqBodyLength: number;
  reqTruncated: boolean;
  respHeaders: string;
  respBody: string;
  respBodyLength: number;
  respTruncated: boolean;
  statusCode: number;
  dnsTiming: number;
  tcpTiming: number;
  tlsTiming: number;
  firstSendTiming: number;
  firstReceiveTiming: number;
  totalFinishTiming: number;
  redirectTiming: number;
  capturedAtMs: number;
}

export interface PrismNativeRequestRecord {
  kind: 'request';
  url: string;
  method: string;
  reqHeaders: string;
  reqBody: string;
  startedAtMs: number;
}

export interface PrismNativePatchedEvent {
  kind: 'patched';
  url: string;
  method: string;
  reqHeaders: string;
  startedAtMs: number;
  promise: Promise<object>;
}

export type PrismNativeNetEvent =
  PrismNativeNetRecord | PrismNativeRequestRecord | PrismNativePatchedEvent;

export interface PrismPatchProbeResult {
  loadOk: boolean;
  getCreateHttp: boolean;
  setOk: boolean;
  verified: boolean;
}

export const install: (groupId?: number) => number;
export const start: () => number;
export const stop: () => number;
export const remove: () => number;
export const setCallback: (cb: (event: PrismNativeNetEvent) => void) => void;
export const isSupported: () => boolean;
export const capability: () => number;
export const probeRequestStage: () => number;
export const probePatchHttp: () => PrismPatchProbeResult;
export const patchHttp: () => number;
export const restoreHttp: () => number;
