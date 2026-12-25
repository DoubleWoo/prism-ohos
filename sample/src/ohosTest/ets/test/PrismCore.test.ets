/**
 * Prism 核心逻辑的单元测试。覆盖三类不需要 UI/系统能力就能判定的行为：
 * 配置合并、网络记录的内存上限、采集熔断。
 */
import { describe, beforeEach, it, expect } from '@ohos/hypium';
import { PrismConfig } from '@prism/ohos';
import { SafeRun } from '@prism/ohos/src/main/ets/utils/SafeRun';
import { NetStore } from '@prism/ohos/src/main/ets/provider/NetStore';
import { NetRecord, MAX_NET_RECORDS, netStatusText } from '@prism/ohos/src/main/ets/model/NetRecord';

/** 造一条记录；bodyChars 控制响应体预览长度，用来触发字符预算淘汰。 */
function makeRecord(seq: number, bodyChars: number): NetRecord {
  const body: string = bodyChars > 0 ? 'x'.repeat(bodyChars) : '';
  return {
    id: `net_${seq}`,
    timeText: '12:00:00',
    startedAt: seq,
    url: 'https://example.com/api',
    method: 'GET',
    statusCode: 200,
    costMs: 10,
    reqBytes: 0,
    respBytes: bodyChars,
    contentType: 'application/json',
    error: '',
    respPreview: body,
    truncated: false,
    respHeaders: '',
    reqHeaders: '',
    reqPreview: ''
  };
}

export default function configTest() {
  describe('PrismConfigTest', () => {
    beforeEach(() => {
      PrismConfig.reset();
    });

    // 默认只开视图与崩溃，其余五个模块必须默认关闭
    it('defaultModules', 0, () => {
      expect(PrismConfig.modules.view).assertTrue();
      expect(PrismConfig.modules.crash).assertTrue();
      expect(PrismConfig.modules.data).assertFalse();
      expect(PrismConfig.modules.file).assertFalse();
      expect(PrismConfig.modules.perf).assertFalse();
      expect(PrismConfig.modules.net).assertFalse();
      expect(PrismConfig.modules.system).assertFalse();
    });

    // 不传 options 时不能改动任何现有配置
    it('applyWithoutOptions', 0, () => {
      PrismConfig.apply();
      expect(PrismConfig.mountOnStart).assertTrue();
      expect(PrismConfig.modules.view).assertTrue();
      expect(PrismConfig.modules.net).assertFalse();
    });

    // 只传一个模块时，未传的字段回落到默认值而不是被清成 false
    it('applyPartialKeepsDefaults', 0, () => {
      PrismConfig.apply({ modules: { net: true } });
      expect(PrismConfig.modules.net).assertTrue();
      expect(PrismConfig.modules.view).assertTrue();
      expect(PrismConfig.modules.crash).assertTrue();
      expect(PrismConfig.modules.perf).assertFalse();
    });

    // 显式传 false 必须能关掉默认开启的模块
    it('applyExplicitFalse', 0, () => {
      PrismConfig.apply({ modules: { view: false, crash: false } });
      expect(PrismConfig.modules.view).assertFalse();
      expect(PrismConfig.modules.crash).assertFalse();
    });

    // mountOnStart 单独可关，且不影响模块开关
    it('mountOnStartFalse', 0, () => {
      PrismConfig.apply({ mountOnStart: false });
      expect(PrismConfig.mountOnStart).assertFalse();
      expect(PrismConfig.modules.view).assertTrue();
    });

    // reset 之后必须回到初始状态，destroy/disable 依赖这一点
    it('resetRestoresDefaults', 0, () => {
      PrismConfig.apply({ mountOnStart: false, modules: { view: false, net: true } });
      PrismConfig.reset();
      expect(PrismConfig.mountOnStart).assertTrue();
      expect(PrismConfig.modules.view).assertTrue();
      expect(PrismConfig.modules.net).assertFalse();
    });
  });

  describe('NetRecordTest', () => {
    // 有错误信息时列表显示「失败」，否则显示状态码
    it('netStatusText', 0, () => {
      expect(netStatusText(200, '')).assertEqual('200');
      expect(netStatusText(404, '')).assertEqual('404');
      expect(netStatusText(0, 'DNS 解析失败')).assertEqual('失败');
    });
  });

  describe('NetStoreTest', () => {
    beforeEach(() => {
      NetStore.reset();
    });

    // 超过 300 条时从最旧的开始丢，最新的一条必须在最前
    it('trimToRecordLimit', 0, () => {
      for (let i = 0; i < 305; i++) {
        NetStore.append(makeRecord(i, 0));
      }
      expect(NetStore.count()).assertEqual(MAX_NET_RECORDS);
      expect(NetStore.list()[0].id).assertEqual('net_304');
    });

    // 单条不超限，但累计字符数超过 2MB 预算时同样要淘汰
    it('trimByCharBudget', 0, () => {
      for (let i = 0; i < 7; i++) {
        NetStore.append(makeRecord(i, 300000));
      }
      expect(NetStore.count()).assertEqual(6);
    });

    // clear 只清记录，列表必须为空
    it('clearEmptiesStore', 0, () => {
      NetStore.append(makeRecord(1, 0));
      NetStore.clear();
      expect(NetStore.count()).assertEqual(0);
    });
  });

  describe('SafeRunTest', () => {
    // 正常路径原样返回，不吞值
    it('returnsValueOnSuccess', 0, () => {
      const value: number = SafeRun.run<number>('test', () => 42, -1);
      expect(value).assertEqual(42);
    });

    // 抛异常时返回兜底值，异常不得冒泡
    it('fallsBackOnThrow', 0, () => {
      const value: string = SafeRun.run<string>('test', () => {
        throw new Error('boom');
      }, 'fallback');
      expect(value).assertEqual('fallback');
    });
  });
}