# 接入指南

接入 Prism 只有三件事：**加依赖** → **`init()` 一行** → **配好构建期闸门**。业务代码一行都不用改。

---

## 1. 环境要求

| 项 | 要求 | 不满足会怎样 |
|---|---|---|
| DevEco Studio | 5.0 及以上 | 低版本无法编译 HAR |
| 编译 SDK | `compatibleSdkVersion` ≥ `5.0.0(12)` | 编译报错 |
| 设备 / 模拟器 | API 12 及以上 | 无法安装 |
| 网络模块零侵入 | 系统 API 24+ | 自动降级：网络页无数据，其余六个模块正常 |
| 网络模块拿 URL | 系统 API 26+ | API 24–25 只有响应侧数据，列表里没有 URL |

拿当前设备版本：`hdc shell param get const.ohos.apiversion`。

## 2. 加依赖

### 方式 A：从 OHPM 中心仓安装（推荐）

```bash
ohpm install @prism/ohos
```

命令会自动写进模块级 `oh-package.json5`；手写等价：

```json5
{
  "dependencies": {
    "@prism/ohos": "1.0.0"
  }
}
```

### 方式 B：本地路径依赖

改源码调试、或要基于仓库里未发布的分支开发时用这个。把 `prism_har/` 目录拷到宿主工程里（或与宿主工程同级），在**模块级** `oh-package.json5`（不是工程根的那个）加：

```json5
{
  "dependencies": {
    "@prism/ohos": "file:../prism_har"
  }
}
```

然后执行 `ohpm install`，或直接 Sync。

### 方式 C：作为 Module 引入

DevEco → `File` → `New` → `Import Module`，选 `prism_har` 目录，再在宿主模块的 `oh-package.json5` 里加 `"@prism/ohos": "file:./prism_har"`。

三种方式拿到的包内容完全一致，`main` 都指向 `Index.ets`，只有 `Prism`、`PrismConfig`、`PrismOptions`、`PrismModules`、`ResolvedModules`、`PrismModule`、`PrismNetInterceptor`、`PrismInterceptorStatus` 八个符号对外。

## 3. 初始化

必须放在 `onWindowStageCreate`，**不能放 `onCreate`**：

```typescript
// EntryAbility.ets
import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { Prism } from '@prism/ohos';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index');

    Prism.init(this.context, windowStage, {
      mountOnStart: true,
      modules: { view: true, data: true, file: true, crash: true, perf: true, net: true, system: true }
    });
  }

  onDestroy(): void {
    Prism.destroy();
  }
}
```

为什么必须是这里：面板要挂到 window 的浮层上，需要 `UIContext`，而 `UIContext` 由 `windowStage` 提供。`onCreate` 阶段还没有 `windowStage`，只能拿到 ability 的 `context`。

几个行为细节：

- **幂等**：重复调用 `init()` 只打一条 `[Prism] 重复初始化已忽略` 警告，不会挂两个球。
- **挂载重试**：`loadContent` 后页面可能还没起来，面板挂载失败会每 100ms 重试一次，最多 20 次（约 2 秒），仍失败就留一条日志放弃。
- **`loadContent` 前后都行**：`init()` 自己会等 `UIContext` 就绪。
- **`onDestroy` 里调 `destroy()`**：停采集、摘崩溃监听，但**保留** `<filesDir>/prism_crashes.json`（崩溃事件由系统在下次启动时投递，退出就删等于只能看一次）。

## 4. 选模块

默认只开「视图」和「崩溃」两个轻量模块，其余要显式打开：

| 模块 | 默认 | 打开后的代价 |
|---|---|---|
| `view` | 开 | 无，手动点「采集」才扫树 |
| `crash` | 开 | 旁听 `hiAppEvent`，不接管崩溃 |
| `data` | 关 | 读 AppStorage / 数据库 / Preferences 文件 |
| `file` | 关 | 只读遍历沙箱目录 |
| `perf` | 关 | 测帧率时占 UI 线程 |
| `net` | 关 | 注册系统 HTTP 只读拦截器，常驻内存缓冲 |
| `system` | 关 | 一次系统信息采集 |

推荐两种配法：

```typescript
// 日常开发：只留最轻的两个
modules: { view: true, crash: true }

// 联调期：全开
modules: { view: true, data: true, file: true, crash: true, perf: true, net: true, system: true }
```

`mountOnStart: false` 时 `init()` 不挂球，由宿主自己选时机调 `Prism.show()`（比如某个隐藏入口连点五下）。

## 5. 悬浮球怎么用

初始化后右下角出现一个球：

| 操作 | 效果 |
|---|---|
| 拖动 | 跟手移动，松手吸附到最近的左 / 右边缘 |
| 点一下 | 展开全屏面板（按上次停留的 tab） |
| 点面板外遮罩 | 收起面板 |
| 点面板右上角 × | 收起面板 |

球的触摸范围恰好只有球本身那 48vp，其余区域完全不拦截，宿主页面照常滚动点击。球上不显示任何实时数值——指标统一在面板里看。

## 6. 第二道闸：让 release 构建直接失败

Cocos/Android 那套 `debugImplementation` 在鸿蒙没有对应物，所以 Prism 用构建期检查补上。**不配也能跑**，因为还有运行期自毁兜底；但配了才能在打包阶段就失败，而不是装到真机上才发现崩。

### 6.1 hvigor 插件（推荐）

1. 把 `hvigor/check-prism-plugin.ts` 拷到宿主工程的 `hvigor/` 目录；
2. 把 `scripts/prism-guard-core.js` 拷到宿主工程的 `scripts/` 目录；
3. 在宿主**工程根**的 `hvigorfile.ts` 里注册：

```typescript
import { appTasks } from '@ohos/hvigor-ohos-plugin';
import { prismReleaseGuard } from './hvigor/check-prism-plugin';

export default {
  system: appTasks,
  plugins: [prismReleaseGuard()]
};
```

4. 正常执行 release 构建。任务 `prism@CheckRelease` 会在每个 HAP 模块的 `assembleHap` 之前运行，发现宿主依赖里还有 `@prism/ohos` 就直接让构建失败。

插件内部只给真正产出 HAP 的节点挂前置任务（`postDependencies: ['assembleHap']`），所以 HAR 模块上不会出现 `assembleHap not found` 的告警。

### 6.2 CLI 兜底

不想动 `hvigorfile.ts` 就挂在命令行 / CI 上：

```bash
node scripts/check-prism.js release --root <宿主工程根目录>
```

- 只检查 `release`：传 `debug` 或不传直接放行；
- 一个 `oh-package.json5` 都没扫到时会**报错退出**（说明 `--root` 指错了，放行等于闸门失效）；
- 允许 `@prism/ohos-no-op` 留在依赖里。

GitHub Actions 示例：

```yaml
- name: Check Prism not in release
  run: node scripts/check-prism.js release --root .
```

### 6.3 运行期自毁（永远生效）

`init()` 进场第一件事就是读 `appInfo.debug`：为 `false` 直接抛异常中断启动，读取失败也抛（宁可工具不可用，也不能让 release 包带着它上线）。控制台会打印一段醒目提示，告诉你从 `oh-package.json5` 移除依赖。

## 7. 第三道闸：no-op 换包

如果宿主需要在 release 里保留 `Prism.init()` 调用（比如同一套代码打两个包），把依赖换成空实现包（同样已发布到中心仓）：

```json5
{
  "dependencies": {
    "@prism/ohos-no-op": "1.0.0"
  }
}
```

再把 import 改成 `from '@prism/ohos-no-op'`。该包导出的符号与主包**完全一致**，所有方法都是空函数，`init()` 不校验构建类型、不挂面板、不启拦截，编译期就被摇掉。

## 8. 接入后验证清单

依次打勾，全部通过说明接入正确：

- [ ] 启动 App，右下角出现悬浮球；拖动后松手能吸附到边缘
- [ ] 点球展开面板，七个 tab 都在；没开启的模块显示「未开启：在 Prism.init 的 modules 里打开」，不会报错
- [ ] 顶栏右侧显示当前页面名（Router 模式下为页面名 + 栈深；Navigation 模式显示 `—`）
- [ ] 视图页点「刷新」能采到组件树，指标不为 0
- [ ] 网络页在宿主发一个请求后出现记录（API 24+；低于此版本显示"系统无观测点"）
- [ ] 崩溃页在触发一次崩溃并重启后能看到那条记录
- [ ] `assembleHap -p buildMode=release` 被闸门拦下（配了第 6 节的话）
- [ ] 卸载依赖后重新编译，工程不残留任何 Prism 引用

## 9. 卸载

```bash
ohpm uninstall @prism/ohos
```

然后删掉 `EntryAbility` 里的 `import` 与 `Prism.init()` / `Prism.destroy()` 两行、`hvigorfile.ts` 里的 `prismReleaseGuard()`，以及拷进来的 `hvigor/check-prism-plugin.ts`、`scripts/prism-guard-core.js`、`scripts/check-prism.js`。

调试期留下的崩溃记录在沙箱里：`<filesDir>/prism_crashes.json`，卸载应用即清空。

---

下一步：[模块说明](./modules.md) 看每个面板具体能做什么，或 [常见问题](./faq.md) 排查"为什么没数据"。