# 参与贡献

Issue 与 PR 都欢迎。动手前请先看完本页——里面有几条 Prism 特有的硬约束，踩了会被打回。

---

## 第一原则：不伤害宿主

Prism 是寄生在别人 App 里的调试工具。任何让宿主应用**行为改变、性能变差、功能异常**的改动，都视为 **P0 缺陷**，优先于一切新功能。

具体到代码，这条原则展开成：

- **不接管**：不替换 `errorManager`，不替换系统网络栈，不阻断请求，不拦截用户事件。
- **不写入**：不写宿主 AppStorage、不写宿主数据库、不建 Preferences 文件、不改组件属性。
- **不常驻**：不开后台定时器；采集要么手动触发，要么由用户显式开启并在关闭时立刻停。
- **不改调用点**：宿主接入只要一行 `Prism.init()`，其余全部零侵入。**任何需要宿主改业务代码的方案都不接受**，哪怕它能让数据更全。

## 第二原则：只对 debug 生效

三道闸不许削弱：

1. 运行期 `PrismGuard.assertDebugOnly()`——读 `appInfo.debug`，为 false 或读取失败都必须抛异常。
2. 构建期 `hvigor/check-prism-plugin.ts` 与 `scripts/check-prism.js`。
3. `@prism/ohos-no-op` 与主包 API 必须保持**完全一致**。

改公开 API 时三处一起改：`prism_har/Index.ets`、`prism-no-op/Index.ets`、`prism-no-op` 的实现。少一处就是 P0。

## 第三原则：拿不到就说拿不到

面板上的每个字段都必须能追溯到一个真实来源。禁止：

- 猜值、兜底成看起来合理的假数据；
- 把编码值原样丢给用户看；
- 恒定不变的字段占位（那不如不显示）。

数据有口径差异的，把差异写进 `docs/faq.md` 与 CHANGELOG，不要在代码里抹平。

---

## 环境准备

| 项 | 说明 |
|---|---|
| DevEco Studio | 5.0 及以上，含 SDK（本项目在 API 26 上开发验证） |
| Node.js | 用于 `scripts/` 下的闸门脚本 |
| 设备 | 模拟器或真机，API 12+；网络模块需要 API 24+ |

## 构建与运行

把下面的 DevEco 安装路径换成你本机的。

```powershell
$env:DEVECO_SDK_HOME = "C:\Program Files\Huawei\DevEco Studio\sdk"
Set-Location F:\code\Huawei\prism

# 打 debug HAP
& "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" `
  assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

产物：`sample/build/default/outputs/default/sample-default-unsigned.hap`

```powershell
$hdc = "C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"

& $hdc install -r "F:\code\Huawei\prism\sample\build\default\outputs\default\sample-default-unsigned.hap"
& $hdc shell aa start -a EntryAbility -b com.prism.sample
```

`aa start` 返回成功不代表画面已就绪，等 8–10 秒再操作。

构建日志里会有一条 `Missing module info for local modules '@prism/ohos'`：样例工程用 `file:` 依赖引入本地 HAR，hvigor 无法把包名映射到工程内的模块名。这是提示性警告，不影响产物。

## 测试

单元测试在 `sample/src/ohosTest/`。**测试寄生在示例 App 而不是 `prism_har` 里**，因为 hvigor 明确不支持给 HAR 模块的 `ohosTest` target 打测试包（会报 `not supported for building an 'ohosTest' target 'HAR'`）。

测试可以通过两种路径引用被测代码：

- `@prism/ohos` —— 走公开 API，等同于宿主真实用法；
- `@prism/ohos/src/main/ets/...` —— 深入内部类（`NetStore`、`SafeRun`）。注意 `useNormalizedOHMUrl` 下禁止跨模块相对路径引用，只能用包路径。

覆盖范围是「不需要界面与系统能力就能判定」的部分：配置合并、网络记录的内存上限、采集熔断。视图 / 系统 / 崩溃这几个依赖 UIAbility 或 inspector 的模块不做单测，靠装机手测。

```powershell
# 1. 编测试包
& "<hvigorw>" --mode module -p module=sample@ohosTest -p product=default -p buildMode=test `
  assembleHap --no-daemon

# 2. 装包
& $hdc install -r "sample\build\default\outputs\ohosTest\sample-ohosTest-unsigned.hap"

# 3. 执行
& $hdc shell aa test -b com.prism.sample -m sample_test -s unittest OpenHarmonyTestRunner
```

最后一行出现 `Tests run: N, Failure: 0, Error: 0` 即通过。

### CI 覆盖什么

`.github/workflows/` 下三条流水线全部跑在纯 Node 上，不需要鸿蒙 SDK：

| 流水线 | 检查内容 |
|---|---|
| `guard` | release 闸门判定逻辑，9 个场景（含「自身 name 不误判」「no-op 放行」「注释不误报」「跳过构建产物」） |
| `meta` | 两个包版本、示例应用版本、CHANGELOG 标题、tag 四者一致；包元数据字段非空 |
| `docs` | README 与 docs 里所有本地链接、图片引用指向真实存在的文件 |

**构建与设备上的单元测试不在 CI 里**：鸿蒙 SDK 需要华为账号与许可，体积数 GB，塞进 GitHub Actions 不现实。这两步必须在本地过；`node scripts/preflight.js` 会把能自动化的部分跑一遍，再提示剩下两步的命令。

## 目录

```
prism_har/           主 HAR（@prism/ohos）
  src/main/ets/
    core/            Prism 入口、配置、状态、崩溃监听、构建闸
    provider/        各模块的数据采集（视图/存储/数据库/偏好/文件/性能/网络/系统）
    ui/              七个面板 + 悬浮球 + 迷你柱状图
    model/           数据结构与阈值常量
    utils/           日志、安全执行包装
  src/main/cpp/      Native NAPI 桥接（dlopen 系统只读 HTTP 拦截器）
prism-no-op/         空实现包（@prism/ohos-no-op）
sample/              演示 App
  src/main/          三个测试入口与演示数据
  src/ohosTest/      单元测试（寄生在 entry，HAR 不支持 ohosTest target）
hvigor/              构建期闸门插件
scripts/             闸门 CLI、公共核心、CI 检查脚本
docs/                文档
```

## 代码约定

### 注释

**只写功能与逻辑说明**：这段代码在做什么、为什么这样做、边界在哪。

禁止出现：开发时间、修改历史、版本号、"TODO 以后改成…"式的散话。版本沿革写进 `CHANGELOG.md`。

```typescript
// ✅ 说明行为与原因
// 采集失败时保留上一次结果：面板空掉比显示旧数据更容易让人误判成"没数据"

// ❌ 时间与历史
// 2026-12-20 改成手动触发
```

### 样式

- 中文注释，英文标识符；缩进 2 空格。
- 类成员之间留一行空行，方法前写清用途，方法内不做逐行复述。
- 所有跨模块调用包 `SafeRun`：调试工具自己出错只能丢失数据，不能让异常冒到宿主。
- 定时器、监听器、native 回调都要有对应的释放路径，写在 `onDetach()` 或 `stop()` 里。

### 常量与阈值

红线阈值集中在 `model/` 下（`ViewTree.ets` 的节点数 / 深度 / 子节点数，`PerfStats.ets` 的卡顿系数等），不要在 UI 里写魔数。改阈值必须在 PR 描述里说明依据。

## 提交前自检

- [ ] `node scripts/preflight.js` 全绿（闸门判定 / 版本一致性 / 文档链接）
- [ ] `assembleHap` debug 通过，无新增告警
- [ ] `aa test` 输出 `Failure: 0, Error: 0`，改过逻辑的要相应补用例
- [ ] 装到设备后七模块逐一点开过一遍，没有空白页、没有报错日志
- [ ] 面板开关十次、切 tab 二十次，内存不持续上涨
- [ ] `node scripts/check-prism.js release --root .` 在移除依赖的情况下通过、保留依赖时失败
- [ ] 改过公开 API 的，`prism-no-op` 已同步
- [ ] 新增的定时器 / 监听 / native 引用都有释放路径
- [ ] 相关文档已更新（尤其 `docs/modules.md` 的口径与限制）

## 发布到 OHPM 中心仓

两个包一起发，版本号必须同步。

### 包内必须有这四个文件

`prism_har/` 与 `prism-no-op/` 各自需要 `oh-package.json5`、`README.md`、`CHANGELOG.md`、`LICENSE`，缺一个或内容为空都过不了审核。注意这是模块目录下的副本，和仓库根的同名文件是两回事。

### 一次性准备

1. 在 https://ohpm.openharmony.cn 注册并完成实名认证
2. 生成密钥对，**必须设密码**（空密码发布会被拒）：

   ```bash
   ssh-keygen -m PEM -t RSA -b 4096 -f <私钥路径>
   ```

3. 公钥上传到 个人中心 → 认证管理 → 新增
4. 配发布码与地址：

   ```bash
   ohpm config set publish_id <个人中心复制的发布码>
   ohpm config set publish_registry https://ohpm.openharmony.cn/ohpm
   ohpm config set key_path <私钥路径>
   ```

5. 包名里的 `@prism` 是组织 scope，发布账号必须是该组织成员，且组织已通过认证 —— 新组织的审核要等，未通过时发布会报 `Failed to verify the OHPM package group`。

### 配免交互密码

`ohpm publish` 默认交互式询问私钥密码，在脚本或非 TTY 环境会直接卡住（底层调 `stdin.setRawMode`，管道里没有这个方法）。用 `key_passphrase` 一次性配好：

```bash
ohpm config encrypt --crypto_path <组件目录>   # 输入私钥密码，输出 security:xx:...
ohpm config set crypto_path <组件目录>
ohpm config set key_passphrase "security:xx:..."
```

之后 `publish` / `unpublish` 不再询问密码。组件目录就是解密的钥匙，要跟私钥一起备份。

### 发布

```bash
# 1. 两个包都构建 release 产物（字节码，不含源码）
hvigorw assembleHar --mode module -p module=prism_har@default  -p product=default -p buildMode=release --no-daemon
hvigorw assembleHar --mode module -p module=prism_no_op@default -p product=default -p buildMode=release --no-daemon

# 2. 校验包结构，不需要账号
ohpm prepublish prism_har/build/default/outputs/default/prism_har.har
ohpm prepublish prism-no-op/build/default/outputs/default/prism_no_op.har

# 3. 提交审核
ohpm publish prism_har/build/default/outputs/default/prism_har.har
ohpm publish prism-no-op/build/default/outputs/default/prism_no_op.har
```

模块名是 `prism_no_op`（下划线），目录名是 `prism-no-op`（中划线），构建参数里用前者。

### 常见报错

| 报错 | 原因 |
|---|---|
| `contains source code` 警告 | 字节码 HAR 的通用告警。解包确认 `package/` 下只有 `.d.ets` 声明、没有 `.ets` 源码即可忽略 |
| `Failed to verify the OHPM package group` | `@prism` 组织不存在、未认证，或当前账号不在组织内 |
| 命令卡住且无输出 | 非交互环境下的密码提示。按上文配 `key_passphrase` |
| `invalid fetch_timeout value` | `--ft` 单位是毫秒，取值 10000–360000 |
| `sign info inconsistent`（安装时） | 设备上已有不同签名的同包名应用，先 `hdc uninstall` 再装 |

### 签名

本机签名材料在 `F:\code\Huawei\keystore`，`build-profile.json5` 里的密码是 DevEco 密文格式（依赖同目录 `material/` 解密），该文件已 `skip-worktree`，不进仓库。换机器需要重新生成密文。

## PR

- 一个 PR 只做一件事。重构与功能分开提。
- 描述里写清：**现象 → 原因 → 做法 → 怎么验证的**。附截图或日志片段。
- 涉及性能数据的改动，附改动前后同一操作的对比数字。
- 涉及 host 行为的改动（哪怕是"只多一个监听"），请在描述里明确说明代价，并解释为什么不可避免。

## Issue

提 bug 请附：

1. 设备型号 / 系统版本 / API 版本（`hdc shell param get const.ohos.apiversion`）；
2. `[Prism]` 开头的日志片段；
3. `PrismNetInterceptor.status()` 的输出（网络相关问题）；
4. 复现步骤，尽量最小化。

## License

提交的代码默认以 [Apache-2.0](./LICENSE) 授权。