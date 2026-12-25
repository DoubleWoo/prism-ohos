# @prism/ohos-no-op

`@prism/ohos` 的空壳替身包。接口完全一致，内部不做任何事。

## 用途

鸿蒙 hvigor 没有 Gradle 的 `debugImplementation`，无法为不同构建类型声明不同依赖。Prism 的第三道闸靠这个包兜底：**release 构建时把依赖替换成它**，调试代码根本不会进入产物。

```json5
// 构建脚本里按 buildMode 切换依赖来源
"dependencies": {
  "@prism/ohos": "1.0.0"        // debug 构建
  // "@prism/ohos-no-op": "1.0.0"  // release 构建
}
```

替换后宿主的 `import { Prism } from '@prism/ohos'` 语句不需要改，因为两个包导出同名、同签名的 API——`init` / `destroy` / `disable` / `show` / `hide` 等全部存在，调用即返回，不注册任何监听、不创建悬浮窗、不读任何文件。

## 安装

```bash
ohpm install @prism/ohos-no-op
```

通常不需要手动装这个包，它由构建流程在 release 分支自动引入。

## 与主体包的关系

| | `@prism/ohos` | `@prism/ohos-no-op` |
|---|---|---|
| 功能 | 完整调试能力 | 全部为空实现 |
| 体积 | 含 C++ 网络拦截器 | 几 KB |
| 适用 | debug 构建 | release 构建 |

两者版本号始终同步。

## 相关链接

- 源码与完整文档：https://github.com/DoubleWoo/prism-ohos
- 问题反馈：https://github.com/DoubleWoo/prism-ohos/issues

## 许可证

Apache-2.0