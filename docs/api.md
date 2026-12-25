# API 参考

对外只暴露八个符号，全部从包根导入：

```typescript
import {
  Prism, PrismConfig, PrismOptions, PrismModules,
  ResolvedModules, PrismModule,
  PrismNetInterceptor, PrismInterceptorStatus
} from '@prism/ohos';
```

内部路径不对外承诺稳定，不要 `import` 任何 `src/main/ets/...` 下的文件。`@prism/ohos-no-op` 导出完全相同的符号集，换包不改调用代码。

---

## Prism

总入口，全部是静态方法。

### `Prism.init(context, windowStage, options?)`

```typescript
static init(context: common.UIAbilityContext, windowStage: window.WindowStage, options?: PrismOptions): void
```

初始化。按顺序做四件事：校验构建类型 → 合并配置 → 绑定上下文 → 启动崩溃监听与网络拦截 → 按需挂载悬浮球。

| 参数 | 类型 | 说明 |
|---|---|---|
| `context` | `common.UIAbilityContext` | 取沙箱路径与 `bundleInfo` |
| `windowStage` | `window.WindowStage` | 取 `UIContext`，面板挂到它的浮层上 |
| `options` | `PrismOptions`，可选 | 不传走默认：`mountOnStart = true`，只开视图与崩溃 |

行为约定：

- **只生效一次**。重复调用打印 `[Prism] 重复初始化已忽略` 后返回，不会挂第二个球。
- **release 包直接抛异常**。`PrismGuard` 读 `appInfo.debug`，为 `false` 或读取失败都抛，中断 `onWindowStageCreate` 后续流程。
- **必须在 `onWindowStageCreate` 调用**。`onCreate` 阶段没有 `windowStage`。
- 挂载失败每 100ms 重试，最多 20 次（约 2 秒），仍失败留日志 `[Prism] 面板容器挂载失败：UIContext 在 2s 内未就绪`。

### `Prism.show()`

```typescript
static show(): void
```

展开面板。未初始化或 `UIContext` 未就绪时只打日志不动界面：

- 未初始化 → `[Prism] 已 disable/destroy，请重新调用 Prism.init() 后再 show()`
- 上下文未就绪 → `[Prism] UIContext 尚未就绪（loadContent 可能还没完成），面板暂不可用`

配合 `mountOnStart: false` 使用，可以由宿主在某个隐藏入口触发。

### `Prism.hide()`

```typescript
static hide(): void
```

收起面板，不释放任何资源。

### `Prism.toggle()`

```typescript
static toggle(): void
```

在展开与收起之间切换，悬浮球点击走的就是这个方法。

### `Prism.isOpen()`

```typescript
static isOpen(): boolean
```

面板当前是否展开。可用于让宿主自己的 UI 避让面板。

### `Prism.destroy()`

```typescript
static destroy(): void
```

彻底关闭：停所有监听与定时器、摘掉浮层、清空配置与内存缓冲。**保留** `<filesDir>/prism_crashes.json`。

调用后需要重新 `init()` 才能再用。正常在 `UIAbility.onDestroy()` 里调。

### `Prism.disable()`

```typescript
static disable(): void
```

比 `destroy()` 更彻底：连崩溃记录文件与视图缓存一起清掉，用于调试结束、还原环境。

排查"是不是 Prism 影响了宿主"时用它——调完问题消失就是 Prism 的锅。

---

## 配置类型

### `PrismOptions`

```typescript
interface PrismOptions {
  mountOnStart?: boolean;   // init 时是否立刻挂悬浮球，默认 true
  modules?: PrismModules;   // 模块开关，未填的字段走默认值
}
```

### `PrismModules`

```typescript
interface PrismModules {
  view?: boolean;
  data?: boolean;
  file?: boolean;
  crash?: boolean;
  perf?: boolean;
  net?: boolean;
  system?: boolean;
}
```

全部字段可选。默认值：`view = true`、`crash = true`，其余五个为 `false`。

### `ResolvedModules`

```typescript
interface ResolvedModules {
  view: boolean; data: boolean; file: boolean; crash: boolean;
  perf: boolean; net: boolean; system: boolean;
}
```

合并默认值之后的确定结果，`PrismConfig.modules` 的类型。

### `PrismConfig`

配置的运行时快照，一般不需要直接操作：

| 成员 | 类型 | 说明 |
|---|---|---|
| `PrismConfig.mountOnStart` | `boolean` | 当前是否 init 即挂球 |
| `PrismConfig.modules` | `ResolvedModules` | 当前生效的模块开关 |
| `PrismConfig.apply(options?)` | `void` | 合并传入的选项（`init` 内部调用） |
| `PrismConfig.reset()` | `void` | 恢复默认（`destroy` / `disable` 内部调用） |

---

## 模块契约

### `PrismModule`

```typescript
interface PrismModule {
  readonly id: string;      // 模块标识，用于去重与日志定位
  readonly title: string;   // 面板上显示的名字
  onAttach(): void;         // 面板打开、模块被激活：在这里启动采集
  onDetach(): void;         // 切走或面板关闭：必须在这里停采集、释放监听
  refresh(): void;          // 响应用户的手动刷新
}
```

七个内置模块都实现这个契约。面板按注册顺序遍历，只调这四个方法，采集逻辑全部收在模块内部。

---

## 网络拦截器

### `PrismNetInterceptor`

一般不需要手动调用——`Prism.init()` 在 `net` 模块开启时自动 `start()`，`destroy()` / `disable()` 时自动 `stop()`。

| 成员 | 类型 | 说明 |
|---|---|---|
| `PrismNetInterceptor.status()` | `PrismInterceptorStatus` | 当前拦截器状态快照 |
| `PrismNetInterceptor.start()` | `void` | 探测能力并启用（`init` 内部调用） |
| `PrismNetInterceptor.stop()` | `void` | 还原包装、摘掉系统拦截器、清空缓存 |

### `PrismInterceptorStatus`

```typescript
interface PrismInterceptorStatus {
  supported: boolean;  // 系统是否提供只读拦截器（API 24+）
  apiLevel: number;    // 探测到的系统 API 版本
  active: boolean;     // 系统级只读拦截器是否已启用
  patched: boolean;    // createHttp 包装兜底是否已启用
}
```

面板用它解释"为什么没有数据"：`supported = false` 就是这台设备的系统版本没有观测点。

---

## 生命周期时序

```
UIAbility.onWindowStageCreate
  ├─ windowStage.loadContent()
  └─ Prism.init(context, windowStage, options)
       ├─ PrismGuard.assertDebugOnly()        ← 非 debug 抛异常
       ├─ PrismConfig.apply(options)
       ├─ PrismState.bindContext()            ← 绑定 Context 与 windowStage
       ├─ CrashWatcher.start()                ← crash 模块开启时
       ├─ PrismNetInterceptor.start()         ← net 模块开启时（内部再判开关）
       └─ mountOnStart ? 挂球（失败 100ms × 20 重试）

运行期
  ├─ 点球 → Prism.toggle() → 展开 / 收起
  ├─ 切 tab → 当前模块 onAttach()，上一模块 onDetach()
  └─ 点刷新 → 当前模块 refresh()

UIAbility.onDestroy
  └─ Prism.destroy()   ← 保留崩溃记录文件
     或 Prism.disable()  ← 连崩溃记录一起清
```

## 完整示例

```typescript
import { UIAbility, Want, AbilityConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { Prism } from '@prism/ohos';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 这里没有 windowStage，不要在此 init
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        return;
      }
      Prism.init(this.context, windowStage, {
        mountOnStart: true,
        modules: { view: true, crash: true, perf: true, net: true }
      });
    });
  }

  onWindowStageDestroy(): void {
    // 面板随 window 一起销毁，这里无需额外操作
  }

  onDestroy(): void {
    Prism.destroy();
  }
}
```