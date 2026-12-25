# @prism/ohos

鸿蒙应用内调试工具。一个包，七件事，常驻悬浮球唤起，release 一定带不进去。

不连电脑、不改业务代码，把跑在设备上的鸿蒙 App 拆成**视图、数据、文件、崩溃、性能、网络、系统**七束光谱。

## 安装

```bash
ohpm install @prism/ohos
```

## 接入

在 `EntryAbility` 的 `onWindowStageCreate` 里初始化。必须在这里而不是 `onCreate`——`onCreate` 阶段还没有 windowStage，取不到 UIContext。

```typescript
import { Prism } from '@prism/ohos';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index');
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

初始化后右下角出现一个常驻悬浮球：拖动可移动、松手吸附到最近的左右边缘；点球展开面板，点遮罩收回。球的触摸范围只有球本身那 48vp，其余区域完全不拦截，宿主页面照常使用。

## 七个模块

| 模块 | 能看到什么 | 默认 |
|---|---|---|
| 视图 | 组件树逐级下钻、四大体检指标（节点数 / 深度 / 最大子数 / 采集耗时，超上架红线标红）、两点间内边距与最短间距、点选反查、4/8/16vp 全屏网格 | 开 |
| 数据 | AppStorage 键值、沙箱数据库（库 → 表 → 分页数据）、Preferences 文件（读落盘 XML，看到的是真值） | 关 |
| 文件 | 5 个沙箱根目录逐级浏览、大小与修改时间、文本预览 | 关 |
| 崩溃 | `hiAppEvent` 旁听 JS 崩溃 / Native 崩溃 / 卡死，含堆栈、线程、前台状态，跨启动保留 50 条 | 开 |
| 性能 | FPS、最慢帧、卡顿帧、丢帧、两套卡顿率口径；PSS / 独占内存 / 显存 / CPU 快照 | 关 |
| 网络 | 状态码、请求/响应头、请求/响应体、耗时分段（DNS / TCP / TLS / 首包 / 总） | 关 |
| 系统 | 设备信息、应用信息、权限清单（敏感权限标红、授予状态） | 关 |

默认关闭的模块不是没实现，是刻意的：网络要旁路、数据与文件要读沙箱、性能要占用 UI 线程，这些代价应当由开发者显式选择承担。

## 零干扰承诺

旁路观测：不修改系统网络栈、不包装 WebSocket、不解析二进制流、不改 AppStorage、不写数据库。

- 网络监控走 API 24+ 官方 C/C++ HTTP 全局只读拦截器（`OH_Http_AddReadOnlyInterceptor`）。宿主和三方 SDK 通过 `@ohos.net.http`、`net_http.h`、`rcp` 发出的请求自动进面板，**没有任何需要改宿主代码的入口，上线前不用回改代码**。低于 API 24 时 `dlopen` 失败即优雅降级。
- HAR 自身不声明任何权限。集成后不会往宿主的权限清单里新增任何条目。
- 不接管崩溃：只旁听 `hiAppEvent`，不替换 `errorManager`，不阻止进程退出。
- 不写宿主：面板状态走私有发布订阅，不碰宿主 AppStorage；Preferences 只读磁盘 XML。

怀疑是 Prism 影响的？调 `Prism.disable()`，问题消失就是我们的锅。

## release 一定带不进去

鸿蒙 hvigor 没有 Gradle 的 `debugImplementation`，所以用三道独立机制拦住：

1. 运行期自毁：`init()` 读 `appInfo.debug`，为 false 直接抛异常中断启动
2. 构建期拦截：hvigor 插件在 `assembleHap` 前检查依赖，命中即中止构建
3. 产物期保证：release 构建用 `@prism/ohos-no-op` 替换本包，产物里根本没有调试代码

## 环境要求

| 项 | 要求 |
|---|---|
| DevEco Studio | 5.0 及以上 |
| API | 12 起可用（网络模块需 24+，低于则自动降级） |
| 设备 | 真机或模拟器 |

## 相关链接

- 源码与完整文档：https://github.com/DoubleWoo/prism-ohos
- 问题反馈：https://github.com/DoubleWoo/prism-ohos/issues

## 许可证

Apache-2.0