/**
 * 示例应用的入口。负责准备演示数据（数据库、文件、AppStorage、偏好），
 * 并按正确顺序初始化 Prism：先 loadContent，再 init。
 */
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { relationalStore } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { Prism } from '@prism/ohos';

/**
 * 演示用 UIAbility。演示数据的准备全部放在 onCreate，
 * 保证面板第一次打开时每个模块都有内容可看。
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.prepareDemoDb();
    this.prepareDemoFiles();
  }

  /**
     * 造四类演示文件：小文本、JSON、1.2MB 大日志、二进制。
     * 分别对应预览、滚动、截断、非文本四种展示路径。
     */
  private prepareDemoFiles(): void {
    try {
      const dir: string = `${this.context.filesDir}/demo`;
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir);
      }

      const small: string = `${dir}/note.txt`;
      this.writeText(small, '这是 Prism 文件模块的演示文本。\n第二行：用于确认换行与滚动表现。\n第三行：只读，不提供任何写操作。');

      const json: string = `${dir}/config.json`;
      this.writeText(json, '{\n  "appName": "Prism Sample",\n  "modules": ["view", "data", "file", "system"],\n  "debugOnly": true\n}');

      const big: string = `${dir}/big.log`;
      const line: string = '[2026-12-23 10:00:00] render page cost=16ms nodes=1210\n';
      let buf: string = '';
      while (buf.length < 1200 * 1024) {
        buf += line;
      }
      this.writeText(big, buf);

      const bin: string = `${dir}/icon.bin`;
      this.writeText(bin, '\u0000\u0001\u0002binary demo');

      console.info('[Sample] demo files ready');
    } catch (e) {
      console.error('[Sample] demo files 初始化失败: ' + JSON.stringify(e));
    }
  }

  /** 覆盖写入文本。用 TRUNC 打开，重复启动也得到同样的内容。 */
  private writeText(path: string, content: string): void {
    const file: fileIo.File = fileIo.openSync(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, content);
    } finally {
      fileIo.closeSync(file);
    }
  }

  /**
     * 准备两个演示库：note（3 行）与 event_log（60 行）。
     * 只有表为空时才插入，重复启动不会越积越多。
     */
  private async prepareDemoDb(): Promise<void> {
    try {
      const store: relationalStore.RdbStore = await relationalStore.getRdbStore(this.context, {
        name: 'prism_demo.db',
        securityLevel: relationalStore.SecurityLevel.S1
      });
      await store.executeSql(
        'CREATE TABLE IF NOT EXISTS note (id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
          'title TEXT NOT NULL, body TEXT, created_at INTEGER)');

      const rs: relationalStore.ResultSet = await store.querySql('SELECT COUNT(*) AS c FROM note');
      let count: number = 0;
      if (rs.goToFirstRow()) {
        count = rs.getLong(rs.getColumnIndex('c'));
      }
      rs.close();

      if (count === 0) {
        await store.executeSql('INSERT INTO note (title, body, created_at) VALUES (?, ?, ?)',
          ['调试笔记 · 首帧耗时', '冷启动首帧 860ms，未超 1100ms 红线', Date.now()]);
        await store.executeSql('INSERT INTO note (title, body, created_at) VALUES (?, ?, ?)',
          ['调试笔记 · 节点数', '首页 1210 节点，需要拆分列表', Date.now()]);
        await store.executeSql('INSERT INTO note (title, body, created_at) VALUES (?, ?, ?)',
          ['调试笔记 · 内存', '前台峰值 320MB', Date.now()]);
      }
      console.info('[Sample] demo db ready, rows=' + count);

      await store.executeSql(
        'CREATE TABLE IF NOT EXISTS event_log (id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
          'tag TEXT, message TEXT, ts INTEGER)');
      const rs2: relationalStore.ResultSet = await store.querySql('SELECT COUNT(*) AS c FROM event_log');
      let logCount: number = 0;
      if (rs2.goToFirstRow()) {
        logCount = rs2.getLong(rs2.getColumnIndex('c'));
      }
      rs2.close();
      if (logCount === 0) {
        const tags: string[] = ['startup', 'render', 'network', 'storage', 'lifecycle'];
        for (let i = 0; i < 60; i++) {
          await store.executeSql('INSERT INTO event_log (tag, message, ts) VALUES (?, ?, ?)',
            [tags[i % tags.length], `第 ${i + 1} 条演示事件，用于验证分页与截断`, Date.now() + i]);
        }
      }
      console.info(`[Sample] event_log ready, rows=${logCount}`);
    } catch (e) {
      console.error('[Sample] demo db 初始化失败: ' + JSON.stringify(e));
    }
  }

  /** 先加载页面再初始化 Prism。这是演示工程，所以模块全开。 */
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        console.error('[Sample] loadContent failed: ' + JSON.stringify(err));
        return;
      }
      console.info('[Sample] loadContent succeeded');
    });

    Prism.init(this.context, windowStage, {
      mountOnStart: true,
      modules: {
        view: true,
        data: true,
        file: true,
        crash: true,
        perf: true,
        net: true,
        system: true
      }
    });
  }

  onWindowStageDestroy(): void {
  }

  /** 退出时彻底关掉 Prism，不留监听和浮层。 */
  onDestroy(): void {
    Prism.destroy();
  }
}
