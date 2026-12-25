<img src="brand/prism-icon-256.png" width="96" align="right" alt="Prism 图标" />

# Prism · 鸿蒙应用内调试工具

[![guard](https://github.com/DoubleWoo/prism-ohos/actions/workflows/guard.yml/badge.svg)](https://github.com/DoubleWoo/prism-ohos/actions/workflows/guard.yml) [![meta](https://github.com/DoubleWoo/prism-ohos/actions/workflows/meta.yml/badge.svg)](https://github.com/DoubleWoo/prism-ohos/actions/workflows/meta.yml) [![docs](https://github.com/DoubleWoo/prism-ohos/actions/workflows/docs.yml/badge.svg)](https://github.com/DoubleWoo/prism-ohos/actions/workflows/docs.yml)

> HarmonyOS in-app debug toolkit —— 一个包，七件事，常驻悬浮球唤起，release 一定带不进去。

不连电脑、不改业务代码，把跑在设备上的鸿蒙 App 拆成**视图、数据、文件、崩溃、性能、网络、系统**七束光谱。

原型是已停更的 Android 开源库 [whataa/pandora](https://github.com/whataa/pandora)：它当年在 Android 上验证过「应用内调试面板」这条路走得通，Prism 把它搬到鸿蒙上，并按鸿蒙的约束重新设计——尤其是**网络监控零侵入**和**release 强制阻断**这两件 Pandora 时代做不到的事。

![Prism 视图面板](docs/images/view.jpeg)

<sub>上图：把一个 1260 节点的深嵌套页面采集出来的样子——节点数与最大子数双双越过上架红线，直接标红。</sub>

---

## 七个模块

| 模块 | 能看到什么 | 默认 |
|---|---|---|
| **视图** | 组件树逐级下钻、四大体检指标（节点数 / 深度 / 最大子数 / 采集耗时，超上架红线标红）、两点间内边距与最短间距、点选反查（类型 / id / 尺寸 / 坐标 / 层级路径 + 红框）、4/8/16vp 全屏网格 | 开 |
| **数据** | AppStorage 键值、沙箱数据库（库 → 表 → 分页数据，每页 12 行）、Preferences 文件（直接读落盘 XML，看到的是真值） | 关 |
| **文件** | 5 个沙箱根目录逐级浏览、大小与修改时间、文本预览（上限 256KB） | 关 |
| **崩溃** | `hiAppEvent` 旁听 JS 崩溃 / Native 崩溃 / 卡死，含堆栈、线程、前台状态、系统原始日志路径，跨启动保留 50 条 | 开 |
| **性能** | FPS、最慢帧、卡顿帧、丢帧、两套卡顿率口径；PSS / 独占内存 / 显存 / CPU 快照 | 关 |
| **网络** | 状态码、请求/响应头、请求/响应体、耗时分段（DNS / TCP / TLS / 首包 / 总） | 关 |
| **系统** | 设备信息、应用信息、权限清单（敏感权限标红、授予状态） | 关 |

默认关闭的模块不是「没实现」，是刻意的：网络要旁路、数据与文件要读沙箱、性能要占用 UI 线程，这些代价应当由开发者显式选择承担。

## 零干扰承诺

Prism 采用**旁路观测**：不修改系统网络栈、不包装 WebSocket、不解析二进制流、不改 AppStorage、不写数据库。

- **网络监控走 API 24+ 官方 C/C++ HTTP 全局只读拦截器**（`OH_Http_AddReadOnlyInterceptor` / `OH_TYPE_READ_ONLY`）。宿主和三方 SDK 通过 `@ohos.net.http`、`net_http.h`、`rcp`、`@ohos.request.cacheDownload` 发出的请求自动进面板，**没有任何需要改宿主代码的入口，上线前不用回改代码**。拦截器不改请求、不改响应、不阻断；低于 API 24 时 `dlopen` 失败即优雅降级。
- **HAR 自身不声明任何权限**。没有 user_grant 权限，集成后不会往宿主的权限清单里新增任何条目；网络模块复用宿主本就持有的 `ohos.permission.INTERNET`（normal 级）。
- **不接管崩溃**：只旁听 `hiAppEvent`，不替换 `errorManager`，不阻止进程退出。
- **不写宿主**：面板状态走私有发布订阅，不碰宿主 AppStorage；Preferences 只读磁盘 XML，不用 `getPreferencesSync`（那会对不存在的 name 创建文件）。
- **三方 SDK 的网络请求在结构上不会「被 Prism 改写」**——只读拦截器从类型上就拿不到改写能力。

怀疑是 Prism 影响的？调 `Prism.disable()`，问题消失就是我们的锅。

## 30 秒接入

包尚未发布到 OHPM 中心仓，先以本地路径接入（把仓库里的 `prism_har/` 放到宿主工程同级目录）：

```json5
// 宿主模块的 oh-package.json5（不是工程根那个）
"dependencies": {
  "@prism/ohos": "file:../prism_har"
}
```

```typescript
// EntryAbility.ets
import { Prism } from '@prism/ohos';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index');
    // 必须在这里初始化：onCreate 阶段还没有 windowStage，取不到 UIContext
    Prism.init(this.context, windowStage, {
      mountOnStart: true,
      modules: { view: true, crash: true, perf: true, net: true }
    });
  }

  onDestroy(): void {
    Prism.destroy();
  }
}
```

初始化后右下角出现一个常驻悬浮球：拖动可移动、松手吸附到最近的左右边缘；点球展开面板，点遮罩收回。球的触摸范围恰好只有球本身那 48vp，其余区域完全不拦截，宿主页面照常使用。

球上**不显示任何实时数值**——指标统一收敛到面板里，由用户主动打开、主动点「开始测帧率」才承担采集开销。

> 完整接入步骤（三种依赖方式、第二道闸配置、验证清单、卸载）见 [`docs/getting-started.md`](./docs/getting-started.md)。

## 三道闸：release 一定带不进去

鸿蒙 hvigor 没有 Gradle 的 `debugImplementation`，所以用三道独立机制拦住：

| 闸 | 时机 | 机制 |
|---|---|---|
| ① 运行期自毁 | `init()` 入口 | 读 `appInfo.debug`，为 false 或读取失败均直接抛异常并中断启动 |
| ② 构建期拦截 | `assembleHap` 前 | `hvigor/check-prism-plugin.ts` 自动拦截；CLI 兜底 `node scripts/check-prism.js release --root <宿主工程目录>` |
| ③ no-op 兜底 | 编译期 | 换用 `@prism/ohos-no-op`，公开 API 与主包完全一致，实现全空 |

任意一道生效都足以挡住。宿主接入第 ② 道闸的步骤见 [`docs/getting-started.md`](./docs/getting-started.md#第二道闸构建期拦截)。

> `Prism.disable()` 是逃生阀：停采集、清网络缓冲、取消挂载重试、卸载浮层，并删除崩溃记录文件。
> `Prism.destroy()`（正常在 `onDestroy` 里调）只停采集、摘崩溃监听，**保留** `<filesDir>/prism_crashes.json`——崩溃事件由系统在下次启动时投递，退出应用就删等于让崩溃模块只能看一次。

## 文档

| 文档 | 内容 |
|---|---|
| [文档索引](./docs/README.md) | 四份使用文档的总目录 |
| [接入指南](./docs/getting-started.md) | 环境要求、三种依赖方式、初始化时序、第二道闸配置、验证清单、卸载 |
| [模块说明](./docs/modules.md) | 七个模块各自能看什么、怎么操作、有哪些已知限制 |
| [API 参考](./docs/api.md) | `Prism` / `PrismConfig` / `PrismNetInterceptor` 的全部公开符号 |
| [常见问题](./docs/faq.md) | 为什么没数据、为什么 release 报错、CPU 为什么超过 100% 等 |
| [变更日志](./CHANGELOG.md) | 每个版本改了什么、为什么改 |

## 目录结构

```
prism_har/       主 HAR（@prism/ohos），仅 debug 生效
  src/main/cpp/  Native NAPI 桥接（dlopen 系统只读拦截器，arm64 / x86_64）
prism-no-op/     空实现包（@prism/ohos-no-op），release 兜底
sample/          演示 App：页面测试 / 崩溃触发 / 网络测试三个入口
hvigor/          release 构建期检查插件
scripts/         release 检查 CLI 与公共核心
docs/            文档
brand/           图标与品牌资产（SVG 源文件 + 多尺寸 PNG）
CHANGELOG.md     版本变更记录
LICENSE          Apache-2.0
```

## 环境要求

| 项 | 要求 |
|---|---|
| DevEco Studio | 5.0 及以上（API 12 起可编译接入） |
| 编译 SDK | `compatibleSdkVersion` ≥ 5.0.0(12) |
| 网络模块零侵入 | 系统 API 24+（低于此版本自动降级为不监测，不影响其余模块） |
| 网络模块拿 URL | 系统 API 26+（24–25 只有响应侧数据，无 URL） |

## 与 Pandora 的差异

| Pandora | Prism |
|---|---|
| 网络日志（headers / body / error） | ✅ 另加耗时分段；**系统级旁路**，宿主与三方 SDK 都不用改 |
| 覆盖 OkHttp / HttpURLConnection | ✅ 覆盖所有走 `@ohos.net.http` 的请求，包括三方 SDK 内部的 |
| 查看沙箱目录 | ✅ 5 个根目录逐级浏览、文本预览 |
| 导出文件到 SDcard | ⛔ 不做，只读工具不替宿主做文件管理 |
| 浏览 SQLite / SharedPref | ✅ 库→表→数据三级；Preferences 文件→键值两级；另加 AppStorage 键值（鸿蒙独有） |
| 编辑数据库 / 偏好 | ⛔ 不做，会把工具从「观察者」变成「参与者」 |
| Select：点控件看属性 | ✅ 类型 / id / 尺寸 / 坐标 / 内容 / 层级路径 + 红框高亮 |
| Hierarchy：任意 UI 层级 | ✅ 全量组件树，逐级下钻 |
| Baseline：拖动控件看间距 | 🟡 静态度量：尺寸、坐标、父子内边距、并列最短间距，但**不能拖动控件**（那要改宿主布局） |
| Gridline：网格对齐 | ✅ 4 / 8 / 16vp 三档 + 中心十字 + 16vp 安全边距 + 刻度 |
| 修改控件属性 | ⛔ 不做 |
| 实时显示当前页面 | ✅ 顶栏常驻（Router 模式；Navigation 模式显示 `—`，不猜） |
| 记录崩溃、兼容三方 crash 库 | ✅ 走 `hiAppEvent`，任何来源的崩溃都收，无需宿主接入 |
| 打开任意页面 / 生命周期历史 | ⛔ 不做，会改变宿主状态；零侵入也拿不到真实生命周期 |

Pandora 没有、Prism 补上的：**性能模块**、**上架指标量化**（1000 节点 / 30 深度 / 60 子节点直接标红）、**敏感权限标红清单**、**零权限**（走 OverlayManager，不需要 `SYSTEM_ALERT_WINDOW`）。

## 质量保障

- **单元测试**：`sample/src/ohosTest/` 下 12 个用例，覆盖配置合并、网络缓冲上限、采集熔断，在设备上跑，当前 `Tests run: 12, Failure: 0`。
- **CI**：三条流水线分别守 release 闸门的判定逻辑、版本与包元数据一致性、文档链接。全部纯 Node，不需要鸿蒙 SDK。
- **静态检查**：`code-linter.json5` 走 DevEco 官方推荐规则集。

鸿蒙构建与设备测试放在本地（SDK 体积数 GB 且需许可，进不了 GitHub Actions）。`node scripts/preflight.js` 一键跑完云端那部分，并打印剩下两步的命令。

## 参与

Issue 与 PR 都欢迎：[提交 Issue](https://github.com/DoubleWoo/prism-ohos/issues) / [发起 PR](https://github.com/DoubleWoo/prism-ohos/pulls)。开工前先看 [`CONTRIBUTING.md`](./CONTRIBUTING.md)——里面写了构建命令、注释规约（只写功能与逻辑，不写时间与版本）和一台机器上的完整验证流程。

任何导致宿主应用功能异常的问题，视为 **P0 缺陷**，优先于一切新功能。

## License

[Apache-2.0](./LICENSE)