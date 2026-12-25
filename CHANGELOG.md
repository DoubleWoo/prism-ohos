# Changelog

本项目遵循语义化版本。对外包名 `@prism/ohos`（主包）与 `@prism/ohos-no-op`（空实现包）保持同版本、同 API。

> 说明：早期条目里提到的 `docs/design.md`、`docs/verification.md`、`docs/review-*.md` 等开发过程文档，已在开源整理时移出仓库。条目文字保留，仅作版本脉络，路径不再有效。

## 1.0.0 — 2026-12-25

首次公开发布：七个诊断模块、三道 release 闸门、网络监控零侵入（API 24+ 系统只读拦截器）在这一版全部就位。

下面的条目按日期倒序记录这一版的开发过程。开发期使用的内部迭代编号（原 v1.3–v2.10）已从标题中移除，只留日期与主题，避免与对外版本线混读。

### 2026-12-25 补上单元测试与 CI

#### 12 个用例，跑在设备上

`sample/src/ohosTest/` 新增 `PrismCore.test.ets`，覆盖三类不需要界面和系统能力就能判定的行为：

- **配置合并**：默认模块开关、只传部分模块时其余回落到默认值、显式传 `false` 能关掉默认开启的模块、`mountOnStart` 单独可关、`reset` 回到初始状态；
- **网络记录上限**：300 条条数上限淘汰最旧、2MB 字符预算淘汰、`clear` 清空；
- **采集熔断**：`SafeRun` 正常路径原样返回、异常时返回兜底值且不冒泡。

实测 `Tests run: 12, Failure: 0, Error: 0`，94ms。

测试没能放进 `prism_har/src/ohosTest`：hvigor 对 HAR 模块的 `ohosTest` target 直接拒绝（`Hvigor task 'assembleHar' is not supported for building an 'ohosTest' target 'HAR'`），只能寄生在 entry 模块。由此带出一个约束——跨模块相对路径引用被 `useNormalizedOHMUrl` 禁掉，要深入测内部类只能用 `@prism/ohos/src/main/ets/...` 这种包路径。

#### 三条 CI，都不依赖鸿蒙 SDK

| 流水线 | 检查内容 |
|---|---|
| `guard` | `scripts/test-guard.js` 的 9 个场景：空目录、模块级依赖、no-op 放行、自身 name 不误判、注释不误报、lock 文件、深层嵌套、跳过构建产物、主包与 no-op 并存 |
| `meta` | 两个包版本、示例应用 `versionName`、CHANGELOG 标题、tag 四者一致；包元数据字段非空 |
| `docs` | README 与 docs 的本地链接、图片引用指向真实文件 |

鸿蒙构建与设备测试进不了 GitHub Actions——SDK 需华为账号与许可、体积数 GB。这个边界写进了 `CONTRIBUTING.md`，并用 `scripts/preflight.js` 在本地把能自动化的部分串起来，再提示剩下两步的命令。

#### 其他

- 新增 `code-linter.json5`，DevEco Code Linter 读官方推荐规则集，测试代码与构建产物不参与检查；
- `sample/build-profile.json5` 增加 `ohosTest` target，`prism_har` 上加了又回退（HAR 不支持）。

### 2026-12-25 开源文档重建，顺带修掉视图模块开关不生效

#### 文档：从开发笔记整理成一套能对外用的文档

原来的 README 有 30KB，一半是实现进度与逐版本验证记录，第一次打开的人要翻很久才知道这是什么、怎么用。重排为按读者分层的结构：

- `README.md` 只留开源首页该有的：定位、七模块能力表、零干扰承诺、30 秒接入、三道闸、文档导航、目录结构、环境要求、与 Pandora 的差异；
- 新增 `docs/getting-started.md`（三种依赖方式、初始化时序、第二道闸配置、验证清单、卸载）、`docs/modules.md`（七模块的能力、操作、口径与边界）、`docs/api.md`（八个公开符号 + 生命周期时序）、`docs/faq.md`（按现象排查）、`docs/README.md`（分层索引）、`CONTRIBUTING.md`（三个第一原则 + 自检清单）；
- 原 README 的「模块实现进度 + 三版验证结果表」已移出仓库：这些是开发过程记录，开源后对使用者没有价值，只保留 CHANGELOG 里的版本脉络；
- `docs/images/` 新增七张实测截图（模拟器 API 26 / 1280×2832），README 主图改成视图页采集 1260 节点后的结果——节点数与最大子数双双标红；
- README 里失效的 `Prism.onForeground()` / `onBackground()` 调用示例已删（这两个 API 在 v2.9 就移除了）。

#### 修复：`PrismModules.view` 开关此前不生效

面板的视图 tab 直接构建 `ViewPanel`，没判断 `PrismConfig.modules.view`，导致 `modules: { view: false }` 只影响其他六个 tab，视图页照旧能采集。改为与其他模块一致：开关关闭时显示「未开启：在 Prism.init 的 modules 里打开」占位。

#### 清理：开发过程文档移出仓库

`docs/` 下与使用无关的过程记录全部移出：设计推演、逐版本验证、代码审查（两轮）、审查修复计划、竞品对比（两份）、多进程可行性、改动审计，共 11 份。它们记录的是"当时怎么想"，对外部读者是噪音，对维护者也已过时；需要追溯设计动机时看 CHANGELOG 对应版本的条目。

`docs/` 现在只剩四份使用文档加索引，与 `brand/`、`docs/images/` 一起构成完整的对外文档面。

#### 其他

- `sample/oh-package.json5` 的 description 去掉遗留的测试文案；
- `.gitignore` 增加 `.shots` 与 `.refs`：前者是 130 多张开发过程截图，后者是竞品源码留档，都不该进仓库（文档用图已精选到 `docs/images`）；
- `brand/` 新增项目图标：三层叠放的磨砂玻璃面板，深色底、满版方形 1024，可直接用于应用图标上传，另附 512/256/128/64 与 3D 字母 `P` 备选。早先的手写矢量稿与玻璃棱镜稿分别归档在 `brand/legacy-vector/`、`brand/legacy-material/`。
- sample 应用的桌面图标与启动页图标换成新图标（`AppScope/.../app_icon.png` 1024、`sample/.../icon.png` 512，调色板压缩后共约 410KB）；README 首页右上角同步换成新图标。

### 2026-12-24 性能模块收窄：只留测帧率与抓内存快照

#### 为什么收

性能面板一度有四个动作（测帧率、抓快照、自动采内存/CPU、内存回落检测）。功能越加越多，能解释清楚的东西却越来越少：

- 自动采样靠 10s 定时器在后台跑，引入 TaskPool 排队、前后台暂停、epoch 作废旧结果一整套状态机，而这些状态本身又会干扰「我正在测的那段帧」；
- 回落检测要靠造 80 万个短命字符串逼 GC 才能下结论，这个动作本身就在改宿主的堆状态，测出来的数容易让人怀疑「是不是工具自己造成的」；
- 对一个「看一眼宿主卡不卡、占多少内存」的工具来说，多出来的这两个按钮带来的是解释成本，不是信息量。

按「宁可少一个数，不要一个说不清的数」收窄：**只保留测帧率和抓内存快照**，全部改为点一次取一次，后台不常驻任何定时器。

#### 具体删掉什么

- `PerfProvider.startAuto()` / `stopAuto()` / `isAutoRunning()` / `autoTick()` / `sampleInPool()` 及配套的 `autoTimer`/`autoBusy`/`autoStartAt`/`epoch`/`autoCount`/`autoMs`/`autoPausedByBackground` 全部移除；
- `gcProbeOnce()` / `isGcRunning()` / `currentPssMb()` 以及 `gcRunning`/`gcBeforeMb`/`gcAfterMb` 移除；
- `tasks/PerfTask.ets` 删除（TaskPool 采样任务不再存在）；
- `PerfSnapshot` 去掉 `autoRunning`/`autoMs`/`taskCostMs`/`gcRunning`/`gcBeforeMb`/`gcAfterMb`；
- `Prism.onForeground()` / `Prism.onBackground()` 移除 —— 它们唯一的作用就是暂停/恢复自动采样，没有定时器之后无事可做。sample 的转发一并删掉。

#### 保留并保留其解释

- **帧率**：`postFrameCallback` 逐帧取时间戳，面板关闭期间才计入。
- **内存快照**：`getPss` / `getPrivateDirty` / `getGraphicsMemorySync` 在主线程同步取，快照耗时如实显示（模拟器 10~50ms）。
- **CPU 瞬时差分**（v2.8 引入，保留）：读 `/proc/self/stat` 的 `utime + stime`，与上一拍差分。面板打开时先静默埋一个基线（`warmupCpu()`，只读一次文件、不开定时器），第一次点快照就有数，此后每点一次更新一次基线。
- 趋势条语义随之改变：不再是时间轴，而是「你手点的采样序列」，点几次画几个点。

#### 顺带把 CPU 口径说清

单核满载 = 100% 是 Linux / 鸿蒙的通用口径，`utime + stime` 是进程所有线程的累加时间，多核并行就会超过 100%（200% = 两个核在跑本进程）。原来面板既不解释这一点，又用固定 80% 标红，多线程应用正常并行时会被无故涂红。

- 面板底部加一行口径说明：单核 100%、200% 的含义、如何换算整机占比、当前核数与标红阈值；
- 标红阈值改为「核数 × 80%」。核数由 `PerfProvider.cores()` 取：先数 `/proc/cpuinfo` 的 `processor` 行，读不到再解析 `/sys/devices/system/cpu/present` 的位图，都失败按 1 核处理，结果缓存。

验证：模拟器读到 4 核（日志「[Prism] 设备核数 4」），说明文字显示「÷ 4（本机核数），超过 320% 标红」；压测期 CPU 107.3% 与 201% 均为黑色，不再误判为过载。

验证：面板只剩一行两个按钮；连点两次「抓内存快照」CPU 从兜底值切到差分值（压测期 201%，压测结束 2.5%）。

### 2026-12-24 CPU 改瞬时口径

`hidebug.getCpuUsage()` 给的是**自进程启动以来的累计平均**。宿主刚起来就被压测，累计基数把瞬时峰值摊平，面板上长期是 0% 上下，测不出东西。

改为主线程读 `/proc/self/stat` 的 `utime + stime`（字段 14/15，tick 按 100Hz 即 10ms），与上一次读数做差分：`(Δticks × 10ms) / 墙钟间隔 × 100`。两次读数间隔小于 200ms 时误差太大，沿用上一次的值；读不到 `/proc`（个别受限设备）才退回 `getCpuUsage()` 兜底。

读 `/proc` 有个坑：`fileIo.readTextSync` 对这种 `stat size = 0` 的虚拟文件返回空串，必须 `openSync(READ_ONLY) + readSync(fd, ArrayBuffer(2048)) + TextDecoder` 才拿得到内容。

验证：压测期面板 202.1%，压测结束回落到 2.5%，同期用 `hdc shell cat /proc/<pid>/stat` 独立差分算得 378%（冲刺尾部），同一量级；读数不再出现 -1%。

#### 顺带修掉：sample 压测把 TaskPool 队列堵死

`PageTestPage` 原实现每 200ms 派 3 个「8 千万次浮点循环」的短任务，60 秒派 900 个。模拟器上单个任务要几秒，任务在队列里越积越多：冲刺按钮早停了，进程还在 300% 上跑好几分钟。

改成派 2 个「到点自停」的长任务（`burnCpu(durationMs)` 内部按 `Date.now()` 判退出，30 秒自动结束），不产生积压。验证：冲刺期 202.1%（正好 2 核），结束后 2.5%。

### 2026-12-24 零干扰体检：三处会影响宿主的点

按「Prism 不得影响宿主」逐模块过了一遍，改掉三处。都不是崩溃级问题，但都属于
「工具在宿主身上做它不该做的事」。

#### 1. native 回调队列无界（`napi_create_threadsafe_function` 的 max_queue_size = 0）
`0` 在 napi 里等于「不限长」。callback 用的是 `napi_tsfn_nonblocking`，不阻塞是真的，
但**队列会无上限地长**：主线程被宿主自己的长任务卡住时，网络线程仍一条条把 `Capture`
塞进来，每条最多 url 4KB + headers 16KB + 请求体 256KB + 响应体 256KB ≈ 0.5MB。
几百条就是上百 MB —— 工具把宿主撑到 OOM，正是零干扰要排除的事。
改为 `MAX_TSFN_QUEUE = 128`：队列满时 `napi_call_threadsafe_function` 返回
`napi_queue_full`，两个 handler 里已有的 `st != napi_ok → delete cap` 分支会把这条记录
直接丢掉。丢一条调试记录可以接受，撑爆宿主不可以。

#### 2. 退到后台仍在自动采样
`Prism.onBackground()` 原先是空实现。帧采集后台本就没有 vsync、链自然挂住，但
`setInterval` 不受前后台影响，内存/CPU 自动采样会一直按 5s（当前 10s）唤醒线程去读
`hidebug`（走 `/proc`）—— 那是真在耗电的东西。
现在 `onBackground` → `PerfProvider.pauseForBackground()` 暂停，`onForeground` →
`resumeFromBackground()` 恢复。曲线历史保留不断档；用户自己点停的不会被误恢复
（靠 `autoPausedByBackground` 标记区分，且 `stopAuto()`/`reset()` 会清这个标记）。

验证：开自动采样 → HOME → 日志「应用退到后台，内存/CPU 自动采样已暂停」→ 回前台 →
「回到前台，内存/CPU 自动采样已恢复」，随后继续出第 2 次采样。

> v2.9 起自动采样整体移除，本条描述的机制与 `onBackground`/`onForeground` 两个 API 一并删掉，
> 性能采集不再有任何后台定时器，此项问题自然消失。

#### 3. `stop()` 漏了退订面板监听
`PerfProvider.start()` 里 `PrismPanelState.subscribe(panelListener)`，`stop()` 没有对应
`unsubscribe`。虽然残留回调只改一个布尔量、不影响宿主，但那是「用户已经关掉采集，
Prism 还在响应宿主 UI 事件」。补上退订。

#### 体检过、确认没问题的
- **不改宿主行为**：不碰 `errorManager`（崩溃只旁听 `hiAppEvent`，不接管进程死亡）、
  不写宿主 `AppStorage`（面板状态走私有发布订阅）、不改窗口属性（只读 `windowRect`
  并订阅 `windowSizeChange`）。
- **触摸范围**：收起态根节点恰好 48vp，触摸拦截只有球那一块；全屏只出现在用户主动
  展开面板 / 开网格 / 开点选时。
- **唯一写盘**：自己的 `prism_crashes.json`（`destroy` 保留、`disable` 删除）。
- **数据库**：`accessSync` 确认文件存在才 `getRdbStore`（避免创建空库），只跑 SELECT，
  `LIMIT` + `COUNT` 上限，ResultSet 全部 `finally` 关闭。
- **异常不外溢**：native handler 全路径 `return OH_CONTINUE` 且 `*isModified = 0` 写在
  所有早退分支之前；ETS 侧采集走 `SafeRun` 熔断。
- **残留**：面板打开期间有 1s 路由轮询与 500ms 面板刷新，都在 `aboutToDisappear` 里清掉；
  面板关闭即不存在。

### 2026-12-24 系统面板精简：移除 targetSdk / 最低兼容 / 自检

系统 › 应用 tab 原先显示「targetSdk 50000012」「最低兼容版本码 1000000」，第四个子 tab
还有一整页「自检」。三者都被判定为对开发者无价值且易误读，最终决定**直接移除**，
而不是想办法把它们显示得好看一点。

#### targetSdk 为什么不能显示
`BundleInfo.targetVersion` 对应 app.json5 的 `targetAPIVersion`，是**编码整数**：高位放主次
版本、低 6 位才是 API 号。`build-profile.json5` 写 `"5.0.0(12)"`，拿到的就是 `50000012`
——`12` 是 API，`5` 是 HarmonyOS 主版本。解码它需要猜「主版本占几位、次版本占几位」的布局，
一旦华为改编码规则就会静默显示成错误的版本号。为一行信息承担猜错的风险不划算，所以删除。
开发者要看这个值，`build-profile.json5` 里就是明文。

#### 「最低兼容」是口径错误，且拿不到正确的值
原标签「最低兼容版本码」取的是 `minCompatibleVersionCode`，来自 app.json5 同名项，是
**versionCode 口径**（分布式场景下可被装配的最低应用版本），不是「最低兼容系统 API」。
两者数值恰好相同时看起来像复制粘贴 bug，不同时就会误导。

真正的那个（`compatibleSdkVersion` → module.json 的 `minAPIVersion`）**运行时没有暴露**。
实测 `Object.keys(bundleInfo)` 的完整清单只有两个版本字段：

```
name|vendor|versionCode|versionName|buildVersion|minCompatibleVersionCode|
targetVersion|appInfo|hapModulesInfo|reqPermissionDetails|permissionGrantStates|
signatureInfo|installTime|firstInstallTime|updateTime|routerMap|appIndex|
sandboxCreatorBundleName
```

`ApplicationInfo` 里也没有 `apiCompatibleVersion`（`bm dump` 能看到，但那是 C++ 侧字段，
没被 napi 暴露出来）。拿不到真值就不摆替代品，删除。

#### 保留的字段
`包名` / `版本名` / `版本号` / `应用名` / `debug 标记`。其中 `版本号 1000000` 是原值，
`versionCode` 在 app.json5 里就写的这个数，不是 bug；也没有替它解码成 `1.0.0`，因为
versionCode 的编码规则只是建议、并不强制（很多应用直接用 1、2、3 递增，硬解会编出假版本号）。

#### 「自检」整段删除
原第四段是五条固定结论：构建类型、敏感权限计数、未授权权限计数、请求权限总数，
外加一句「节点数/帧率/内存红线请在视图/性能模块查看」。

问题在于它**不是这个应用的状态，而是一段每次打开都一样的评语**：
- 构件类型（debug/release）在应用 tab 的 `debug 标记` 已经有了；
- 敏感权限与未授权计数只是对权限列表做了一次 `reduce`，而权限 tab 本身就能逐条看；
- 最后那句「请去别的模块看」是纯文字占位。

面板的可信度靠「显示的每个数都是这个应用此刻的真实状态」维持，一段恒定不变的评语会把
它稀释成公告栏。删掉后系统模块只剩 `设备 / 应用 / 权限` 三段，三段都是实采数据。

连带清理：`SystemSnapshot.checks`、`SysSection.Checks`、`SystemProvider.fillChecks()`
全部移除（`perms` 仍保留，权限 tab 依赖它）。

### 2026-12-24 补上 Preferences 查看（P1 欠账）

`docs/design.md` 里 2.6「Preferences 查看」一直挂着 P1，UI 里也留着「P1 实现」占位。
本轮补上，同时更正两处失实表述（此前 README 与 `docs/compare-abner-debug.md` 都把
「SharedPref 浏览」算作已覆盖，实际只有 SQLite 与 AppStorage）。

#### 为什么当初排 P1，以及为什么这个判断是错的
当时的理由是「Preferences 和 AppStorage 都是键值，增量价值不高」。两者覆盖的其实是
不同故障：AppStorage 是**进程内存**里的键值，能回答「这个 key 现在有没有、值对不对」；
Preferences 是**落盘**的键值，回答的是「有没有真的存下去」。像「明明保存了、重启就没了」
这种问题，AppStorage 里一切正常，只有把落盘内容摊开才看得见。

#### 实现选择：读 XML 文件，不用 getPreferencesSync
- `preferences.getPreferencesSync(ctx, { name })` 对**不存在的 name 会创建文件**。
  调试工具每点开一次面板就往宿主沙箱落一个新文件，是「参与者」行为，与零干扰原则冲突。
  所以只对 `listFileSync(preferencesDir)` 枚举出的真实文件操作。
- 落盘格式本身就是明文 XML（实测 API 26）：
  `<preferences version="1.0"><double key="launch_count" value="128.000000"/><string key="nickname">棱镜测试用户</string><bool key="is_vip" value="true"/></preferences>`。
  读文本零副作用、不需要额外权限，而且看到的是**磁盘上的真值** —— 实例读到的可能含未
  flush 的内存值，排查持久化问题时恰恰不该看那份。
- 新增 `provider/PrefProvider.ets`：`listFiles()` 滤掉 `<name>.lock`（实例锁，不是数据）
  与隐藏文件；`read()` 用 exec 循环解析（与 `ViewTree.parseRect` 同一套写法），
  处理 XML 实体反转义、`<set>` 内部元素摊平、未知标签原样保留不丢信息。

#### 两个必须知道的格式细节
- **宿主 putSync 一个整数，落盘写成 `<double ... value="128.000000"/>`** —— 类型是 double
  不是 int。展示时抹掉尾随零（`trimNumber`），否则开发者会以为自己存错了类型。
- `preferencesDir` 实际指向 **`haps/<module>/preferences`**，不是 `base/preferences`。
  早期按 `base/preferences` 找文件会得到一个空目录。

#### UI
「数据」面板的「偏好」段改成两级：文件列表（名字 + 大小）→ 键值列表（key / 预览 / 类型）。
类型统一映射成 `number` / `string` / `boolean` / `set`，长值截断 160 字。
只读，不提供编辑与删除。

#### 顺带
- `PrismDataPanel` 的 chip 切换逻辑从「只在数据库时刷新」改成「数据库与偏好都刷新」，
  宿主可能刚建了库或刚写了偏好。
- sample 的 `aboutToAppear` 增加 `seedPreferences()`，造 `demo_settings`（含中文、bool、
  整数）与 `demo_cache`（含毫秒时间戳、长 token）两个文件用于验证。

### 2026-12-24 补齐 Pandora 最后两项缺口：点选反查 / 当前页面

v2.3 之后复盘 Pandora 的四组能力，剩下两处「能做但没做」的：Select（点界面上的控件看属性）
与 "Show the current Activity in real time"。本轮补齐，同时修掉一个一直存在、只是没被踩到的
overlay 命中问题。

#### 一、点选反查（对标 Pandora 的 Select）
- 新增 `float/SelectOverlay.ets`：全屏透明层，轻点屏幕上任意位置 → 反查视图树 → 汇报
  **类型 / id / 尺寸 / 左上角坐标 / 内容 / 从根到该节点的层级路径**，并在该节点身上描红框。
- 命中算法在 `ViewProvider.hitTest()`：收集**所有**包含该点的节点，取**面积最小**者。
  为什么不「从根往下递归、命中就停」：子节点可能超出父容器（浮层、绝对定位角标），
  按包含关系下钻会漏；且同一块区域常被多层容器重叠，面积最小的才是眼睛看到的那一块。
  面积相同时取更深的，保证命中叶子而不是包着它的容器。
- 入口是视图面板右上角的「点选」，与「网格」互斥（`PrismPanelState.setSelect(true)` 会关掉 grid）：
  两层都是全屏 overlay，叠在一起只会互相挡。
- 关掉点选会自动回到面板 —— 用户点选的目的是看属性，不是离开面板。

#### 二、当前页面路由
- 新增 `provider/RouteProvider.ets`，走 `UIContext.getRouter().getState()`。
  **字段语义实测（API 26）**：`path` 只给到模块目录（`"pages/"`），页面名在 `name`（`"Index"`），
  `index` 从 1 起算（单页时 = 1，不是 0）。所以显示用 `name`，完整路径由 `path + name` 拼出，
  栈深直接用 `index`。
- 显示位置在面板顶栏（`PRISM · DEBUG ONLY` 右侧），默认短名，点一下切成完整路径；
  压栈时跟 `+N`。Navigation 模式的页面不走 router 栈，此时显示 `页面 —`，不猜也不编。
- 页面切换不会通知 overlay，只能低频轮询：面板存在期间每 1s 读一次，值不变就不 setState
  （不触发重绘），面板关闭时 `clearInterval`。这是同步读一个内存状态，不是帧回调、不采集。

#### 三、修掉 overlay 的点击命中问题（影响的不只是新功能）
做点选时发现两个坑，都记进 `docs/design.md` 附录 C 级别的经验：

1. **父容器挂 `onClick` 会抢走子节点的事件。** 最初把点击挂在根 `Stack` 上，结果点顶栏
   「关闭」变成了「点选到 Scroll」，`close()` 一次也没执行。
2. 反过来，**把点击从根移到「空的全屏 Column 底盘」上时又完全收不到事件** ——
   根 Stack 有子节点所以参与命中，空底盘没有。

最终结构：**只有根节点挂 `onClick`，内部按坐标自己分区**（顶栏右侧 110vp = 关闭、
底部 90vp = 结果卡片区忽略、其余 = 点选）。顶栏的「关闭」按钮只保留视觉，不再依赖自身
onClick —— `dispatch()` 里有完整注释。

顺带确认网格层不受影响：它的关闭按钮与「点空白关闭」实测都正常（子节点能收到事件，
前提是父容器没抢）。

#### 四、高亮框的坐标偏移（39vp）
`$rect` 的原点在**窗口顶部**（含状态栏区域），而浮层组件自己的原点在**状态栏下方**。
实测两者差 39vp，第一次画出来的红框整体比目标低了一个状态栏的高度。
校正方式：用同一次点击事件里 `windowY - y` 的差换算出这段偏移（不写死 39），
高亮框 `position` 减掉它；卡片上展示的坐标仍用 `$rect` 原值 —— 那才是开发者理解的「相对窗口」坐标。

### 2026-12-24 对齐 Pandora：请求头 / 视图度量 / 网格线

对照 `whataa/pandora` 的官方功能清单逐项排查后，确认三个真缺口并按此顺序补齐。
（其余四项 —— 编辑数据库、改组件属性、导出文件、记录页面生命周期 —— 属主动不做，
理由见 README「与 Pandora 的差异」：那些会把工具从「观察者」变成「参与者」。）

#### 一、网络详情补请求头（含一处结论修正）
- `NetRecord` 加 `reqHeaders`，`PrismNetCapture.recordGlobal` 优先取本事件自带的请求头，
  为空时回退到 pending 队列里那条 request 事件；`clampHeaders()` 统一做「规范化 + 截断」：
  系统给的请求头是 `k:v`（键小写、冒号后无空格），直接摊在面板上很难读，统一成 `k: v`；
  响应头第一行是状态行（`HTTP/2 200`）没有冒号，原样保留。上限 2000 字符。
- **结论修正：此前判定「系统永不提供请求头」是错的。**
  当时的诊断请求（sample 的「原生 http 直连」）根本没带 `header`，所以
  `OH_Http_Interceptor_Request.headers` 为 null，被误读成平台不填充。
  补上一组自定义头后实测：系统在**请求确实带了 header 时是会填充的**，
  格式为 `k:v`（键小写）；只有没设自定义头时才是 null。
  也就是说请求头本来就在零侵入路径的覆盖范围之内。
- 因此**没有采用「启用 createHttp 包装换取请求头」的方案**：它换不来任何额外数据，
  只会把工具插进宿主的 `createHttp` 调用路径。`tryPatch()` 的启用条件保持原样
  （仅 API < 24 的 `!supported` 分支），项目仍是纯零侵入。
- 空值文案随之改为「请求头：该请求未设置自定义请求头」—— 系统只在有头时填充，
  空即代表没设，不必再区分「没观察到」。
- C++ 侧的 `appendJsHeaders()`（遍历 `options.header` 拍平成文本）保留，
  作为 API < 24 包装路径的一部分；相关注释里的旧结论已一并更正。

#### 二、视图树节点度量与间距（对标 Pandora 的 Select / Baseline）
- `ViewTree` 新增 `RectBox` + `parseRect()`（用 `/-?\d+(?:\.\d+)?/g` 抓前四个数字，
  不依赖 `$rect` 的具体分隔符格式）、`rectWidth()` / `rectHeight()`；
  `ViewNode` 加 `box` 字段。数据侧其实一直都有 `$rect`，只是没展示。
- 视图列表每行右侧显示 `宽×高`，点击一行加入选中（最多两个，第三个把最早的挤出去），
  选中行高亮；底部条显示 A/B 的尺寸、左上角坐标，以及两者的关系：
  - 一个是另一个的祖先：报**内边距**（`B 在 A 内 左 38 · 上 133 · 右 38 · 下 595`），
    这才是树里最常问的问题；
  - 并列两个节点：报**最短可达间距**（`A→B 水平 8 · 垂直 24`），重叠则明确说重叠。
- 尺寸统一换成 **vp**：`$rect` 原值是 px，直接摊给开发者还得自己除一遍 density。
  用 `display.getDefaultDisplaySync().densityPixels` 换算，取不到时兜底 1。

#### 三、两个 ArkUI 声明式陷阱（上机才暴露）
- **`@Builder` 按值传参不参与状态刷新**。统计格子原本是 `StatCell(label, value, ...)`，
  采集完 UI 仍然显示 `0/1000 节点`、`0ms`，而日志明明是 14 节点 / 7ms。
  树的列表看着正常，是因为 `ForEach` 重建了每一项、不是 builder 自己刷新。
  改为 `@Component` + `@Prop`（`ViewStatCell`）走单向同步才真正连上。
- **`ListItem` 里 `Row` 上的 `onClick` 不会让这一行变成 clickable 节点**。
  `dumpLayout` 里整行 `clickable=false`，点上去毫无反应。把 `onClick` 挂到
  `ListItem` 上才收到事件。顺带确认 `ClickEvent` 没有 `stopPropagation`，
  三角按键与整行选中靠「子组件命中即消费」自然分开。

#### 三、网格线 / 标尺模式（对标 Pandora 的 Gridline）
- 新增 `float/GridOverlay.ets`：Canvas 铺 4 / 8 / 16vp 三档可切的网格，
  每 8 小格加深一次（方便数格子），屏幕中心十字、左右各 16vp 的内容安全边距参考线，
  左侧纵向刻度标出 y 值。线足够细、足够淡，能透过网格看清下面的界面。
- 入口在视图面板统计条右侧的「网格」，开关状态挂在 `PrismPanelState.grid`，
  与面板共用一套监听 —— 两者都只决定 `FloatPanelHost` 走哪个渲染分支。
  网格优先于面板：全屏层 + 浮窗层同时存在只会互相挡。
- **必须说明的能力边界**：这一层是全屏 overlay，必然吞掉宿主的全部触摸，而且没有
  任何公开 API 能把触摸转发给下面的页面（`hitTestBehavior` / `responseRegion` 均无效，
  见 `design.md:341`）。所以它是**静态测量**：开网格 → 宿主暂时不可操作 →
  肉眼把元素对齐到网格 → 关网格继续操作。Pandora 能边拖边量是因为它跑在 Android 的
  Window 层，属平台能力差异，不是实现取舍。
- 面板与网格互相切换会重建 `ViewPanel`，导致视图树被清空。给 `ViewProvider` 加了
  `last()` / `clearCache()`：采集结果留一份引用（不额外占内存），`aboutToAppear` 里
  有缓存就直接铺开。这是读缓存、不是采集，不违反「不自动采集」。
  `Prism.disable()` 时清掉，不留宿主的组件树引用。

### 2026-12-24 全量复查后的七项收口

本版处理 `docs/review-2026-12-24-full.md` 的 3 个 P0 + 2 个 P1 + 2 个 P2。
其中 P0-1 是 v2.1 修 A2 时自己引入的回归，本版一并纠正。
上机验证时又发现一处退出时序的误报 ERROR（第八条），一并修掉。

#### 一、tsfn 的「释放」与「调用」进同一临界区（P0-1，一次回归）
- v2.1 让 `Remove()` 做 `napi_release_threadsafe_function(g_tsfn, napi_tsfn_abort)` 再置空。
  **但 `napi_tsfn_abort` 不是「只标记不释放」—— 它和 `napi_tsfn_release` 一样会把
  `thread_count` 减到 0 并立即销毁 tsfn 对象**（本模块创建时 `thread_count = 1`）。
  于是网络线程存在这样的路径：读到 `g_tsfn` 非空 → 主线程 release 并置空 → 网络线程
  用旧指针调 `napi_call_threadsafe_function` → use-after-free。
- 「只 abort 不 release」在实现层不成立，因为 abort 本身含 release 语义。
  改用 `std::mutex g_tsfnMutex`：handler 里把「判空 + 调用」、`Remove()`/`SetCallback()`
  里把「释放 + 置空」分别放进临界区，窗口彻底消失。代价是一次无竞争 lock/unlock，
  相对一次网络 IO 可忽略。
- `SetCallback()` 顺带改成「先建新的、再退役旧的」，`start() → stop() → start()`
  反复开关时不会出现「队列已断但新回调还没装上」的空窗。
- handler 开头的投机判空从裸读 `g_tsfn` 改为 `tsfnReady()`，避免并发读写同一指针的 UB。

#### 二、`PatchHttp` 的模块句柄改用 `napi_ref`（P0-2）
- 之前 `g_patchedHttpModule` 存的是裸 `napi_value`。`napi_value` 只是当前 handle scope
  里的句柄，函数返回后槽位可能被复用成完全不相干的对象 —— 从 `PatchHttp` 到
  `RestoreHttp` 之间隔着任意多次 JS 执行，拿旧 handle 去 `set_named_property`
  轻则改错对象、重则该对象已释放直接崩。
- 改为 `g_patchedHttpModuleRef`（`napi_ref`），`RestoreHttp` 里 `get_reference_value`
  取回再还原，用完 `delete_reference`。建引用失败时把 `createHttp` 摘回去，不留半装状态。
- 该路径只在 API < 24 的 `!supported` 分支启用，当前主流设备走不到 —— 但探测结果显示
  模块属性确实可写、包装确实能装上，只差一个判定就会激活，属必须提前拆掉的雷。

#### 三、`destroy()` 不再删除崩溃记录文件（P0-3）
- `Prism.destroy()` → `CrashWatcher.reset()` → `CrashStore.reset()` → `unlinkSync`。
  而 sample（和任何宿主）都在 `onDestroy` 里调 `Prism.destroy()`。后果是：崩溃事件由系统
  在**下次启动**投递并落盘，用户这次会话看到 → 退出应用 → 文件被删 → 再启动什么都看不到。
  **跨启动回溯是崩溃模块存在的全部理由**，这样等于让它只能看一次。
- 拆开两个语义：`destroy()`（生命周期退出）只 `CrashWatcher.stop()` 摘订阅、保留文件；
  `disable()`（用户主动放弃调试）在这些之后额外 `CrashStore.reset()` 清盘。
- 面板内本来就有「清空」入口（`CrashStore.clear()`），要不要删交给用户。

#### 四、`show()`/`toggle()` 不再把「没 init」报成「UIContext 未就绪」（P1-1）
- 原来两个原因合并成一句 warn，而实际最常命中的是 `disable()` 之后 `inited === false`。
  排查的人会一路去查 windowStage 生命周期，正确答案却是「需要重新 init」。
- 抽出 `Prism.showable()`，分两条提示：「已 disable/destroy，请重新调用 init()」
  与「UIContext 尚未就绪（loadContent 可能还没完成）」。

#### 五、面板改懒构建，视图采集改手动（P1-2）
- `FloatPanel` 加 `visited: boolean[]`，`TabContent` 内容包在 `if (this.visited[i])` 里，
  `Tabs.onChange` 才放行。之前 `Tabs` 在部分场景一次性构建全部 7 个 `TabContent`，于是
  「点开面板」这一个动作同时触发视图树抓取（`getFilteredInspectorTree`，同步、官方注明
  耗时）、数据库目录扫描（`listFileSync`）、崩溃记录与系统信息读取 —— 面板还没画出来，
  主线程先被占住。
- `ViewPanel` 去掉 `aboutToAppear` 里的自动采集，首屏改为说明 + 「采集当前视图树」按钮。
  视图树是快照，用户不看的时候没必要付这个同步开销。

#### 六、`StorageProvider` 按类型分流，不再全量 `JSON.stringify`（P2-1）
- 旧实现对每个 AppStorage key 都 `JSON.stringify(v)` 再截前 160 字符。AppStorage 里放整个
  页面状态树是常见做法，序列化几 MB 的对象要几十到几百毫秒，而结果只留开头那一点，
  还跑在主线程和面板的 `aboutToAppear` 里。
- 改为 `summarize()`：基本类型直接取值，字符串截 40 字符，数组/对象只展开一层（最多 3 项
  / 8 字段），更深层折叠成「N 项 / N 字段」。复杂度从 O(整棵树大小) 降到 O(字段数)。

#### 七、`FileProvider.preview()` 一处排版（P2-2）
- `const limit: ...` 与 `try {` 挤在同一行，是编辑事故残留，拆成两行。

#### 八、退出时序里的一条误报 ERROR（上机实测新增）
- 实测 `terminateSelf → onDestroy → Prism.destroy()`：window 先被销毁，`Prism.destroy()` 里的
  `removeComponentContent` 必然抛 `Internal error. UI execution context not found`，被 catch 后
  用 `console.error` 打出来。
- 这是**正常时序**（浮层随 window 一起由系统回收，既不需要也无法再摘一次），不是故障。
  降级为 `console.warn` 并写明原因 —— 否则开发者在自己应用的退出日志里看到一条 ERROR，
  会以为 Prism 出了问题，正好违背「零干扰」。
- 顺带给 sample 加了一个「验证 · 模拟正常退出（走 onDestroy）」按钮，用于区分
  `destroy()`（保留崩溃记录）与 `disable()`（删除崩溃记录）两条路径。

---

### 2026-12-24 拦截器只读语义坐实 + 指标口径三处修正

本版处理 `docs/review-2026-12-24-core.md` 与 `docs/perf-vs-official.md` 的遗留项（详见 `docs/fix-plan-2026-12-24.md`）。
其中「`removeWatcher` 异步拒绝」一条经核对 SDK 声明属误报，已撤回。

#### 一、拦截器显式声明「没有改包」（`*isModified = 0`）
- 两个 C++ handler 之前把 `isModified` 参数注释掉，从未写过。系统读它之前不会初始化，
  读到的是调用方栈上的残留值。非 0 时系统会认为包被改过，触发整包重新编码 / 长度重算，
  可能导致 `Content-Length` 与 body 不符而请求失败。
- 宿主看到的现象是「请求偶发失败但自己的代码看不出问题」，且依赖栈脏值，换一条调用路径表现就不同，
  基本无法复现。**这与当年潘多拉导致网易云信 SDK 请求失败属同一类风险**：
  观测者把自己不该碰的输出参数留成了不确定状态。
- 现在两个 handler 第一件事就写 `*isModified = 0`，**且写在所有早退分支之前** ——
  早退路径上的脏值同样会出事。函数签名从 `int32_t * /*isModified*/` 改成具名参数。
- 同步修正 `PrismNetInterceptor.ets` 与 cpp 里「isModified 不写」的注释 —— 那是在把 bug 当特性陈述。

#### 二、`Remove()` 不再把 handler 置 nullptr
- `removeAll` 只摘除注册，**无法保证在飞请求不再回调**。系统调用的是 `interceptor->handler`，
  置 nullptr 等于给它一个空函数指针。窗口只有几微秒，但触发条件是「宿主刚好在这个瞬间有网络请求」，
  一旦命中就是进程崩溃，而且崩溃栈还在系统网络框架里。
- 「已卸载」由 `g_installed` 表达即可；handler 是静态函数，生命周期等于进程，本来就不需要释放。
- 改为在 `Remove()` 里用 `napi_tsfn_abort` 释放 tsfn，让 handler 靠 `g_tsfn == nullptr` 早退。
  用 abort 而不是 release：abort 仍会把已入队消息 drain 一遍（`delete cap` 照常执行，内存不泄漏），
  只是 `jsCallback` 置空不再回到 JS；用 release 则未调用消息里的 `Capture*` 会直接丢掉无人 delete，
  而一条 Capture 最多带 256KB 的 body 拷贝。
  > v2.2 修正：这一步单独做并不安全 —— `napi_tsfn_abort` 同样会递减 `thread_count` 并在归零时
  > 立即销毁对象，网络线程仍可能拿着刚失效的指针去调用。v2.2 已改为在互斥锁内完成「释放 + 置空」，
  > 详见本文档 v2.2 第一条。

#### 三、`stop()` 清空 pending 队列
- 新增 `PrismNetCapture.reset()`，`stop()` 里调用。不清的话未配对的 request 会留到下一次 init，
  把新响应对上旧 URL —— 数据凭空错位，比没有数据更糟。
- 配套修一个由此暴露的回归：`tsfn` 被 abort 后，`probed` 仍为 true 导致重装时跳过 `setCallback`，
  `g_tsfn` 永远为 null、handler 全部早退，**网络模块静默失效且不报错**。
  现引入 `callbackBound` 标记，`bindCallback()` 放在 probed 判断之外，stop 时回退。

#### 四、`NetStore.notify()` 合并到下一轮事件循环
- 原来每次 `append` 同步遍历 listener。首屏并发十几个请求、响应在 200ms 内陆续回来时，
  就是十几次 `setState` + 整表重绘（排序 / 截断 / 算颜色），把宿主帧率拉下来 ——
  工具为了展示数据反而制造了它要测量的东西。
- 加 `notifyScheduled` 标记位，突发合并成一次 `setTimeout(0)` 派发。不用 16ms 节流：
  那会让面板看起来延迟半拍，而 `setTimeout(0)` 已经把突发合并够了。

#### 五、FPS 不再少算一帧
- N 个时间戳覆盖 N 个已渲染帧（首帧时间戳是它的起点），原来用 `deltas.length`（= N-1）当分子。
  面板上「150 帧 ÷ 2.515s」自己算出 59.6，而 FPS 显示 59.2，**两个数字对不上**。
- 改为 `deltas.length + 1`，`jankRate` 分母同步，三个百分比指标口径统一。
- 实测：同一窗口 59.2 → **59.6**，与「帧数 ÷ 时长」自洽。

#### 六、基准帧周期 P50 → P20
- 120Hz + LTPO 场景下，高频段 8.3ms 与降频段 16.7ms 混在同一窗口。中位数落在哪一簇取决于
  手指滑动速度，是个不确定的量：落 8.3 → 降频帧整段误报卡顿；落 16.7 → 高频帧完全不计丢帧、指标虚好。
- 改取 P20 低百分位，稳定偏向「这一窗口里系统实际给出的最短合法周期」，不被降频段整体拉高。
- 面板底部补一句 LTPO 说明。**没有**去读 `display.getDefaultDisplaySync().refreshRate` 当基准 ——
  那个值在 LTPO 下滞后于实际渲染，会引入更难解释的偏差。

#### 七、≥1s 的间隔单列为「长停顿」
- 这类间隔可能是页面静止，也可能是主线程被卡死，FrameCallback 模型下无法区分
  （第三方也拿不到触摸事件做归因）。调大阈值会在「静止 2s 再滑」时假阳性，调小会把正常长帧当静止，
  **怎么调都错**。所以不猜：不进 `deltas`、不计入 FPS / 卡顿 / 最慢帧，但单独计数上报。
- `PerfSnapshot` 新增 `longPauseCount` / `longPauseMs`，面板在丢帧行下方显示橙色
  「另有 N 段 ≥1000ms 的间隔，共 X.Xs，未计入上方指标」。
- **累计发生在 `onFrame` 里，不在 snapshot 扫窗口**：一个 5s 的静止间隔，等滑动收尾几秒再打开面板，
  150 帧窗口早就滚过去了，间隔被挤出窗口 —— 扫窗口的写法会让这个指标实际永远看不到。
  它是「本次采集期间发生过几次长停顿」的累计量，随 `start()` / `resetWindow()` 清零。

#### 八、停止后不再显示「待采样」+ 旧值并存
- 原来 FPS 大字看 `running` 而下面帧数看 `frameCount`，点停止后同一屏上「待采样」和「150 帧」并存。
- 有数据就显示（停止后转灰显示上一轮数值），状态行从「未开始」改为
  「已停止 · 上面是上一轮 N 帧的数据」，区分「从未采集」和「测完停了」。

### 2026-12-24 性能面板不再污染自己的数据：面板期暂停 + 恢复过渡期 + 数据不变不重绘

一个调试工具最尴尬的状态：**测出来的数字里混着它自己的开销**。用户打开面板点「开始测帧率」，然后关面板去滑自己的页面——
关面板那一下遮罩消失、宿主全屏重绘，紧接着面板重建、`setState`、布局计算，这几帧的成本全记进了用户的性能数据里。
开发者看到「最慢帧 67.5ms、卡顿率 19.7 ms/s」全红，只会认为自己代码有问题，而那一刻他其实什么都没操作。

同类的另一面是采样本身：面板开着时定时器每秒 `refresh()` 一次，无条件给十几个 `@State` 赋新值，
即使数据一个字节都没变，也会触发一次完整的组件重建与重绘。工具为了展示数据，反而在制造它要测量的东西。

这一版把这两件事一起处理掉。

#### 一、面板打开期间不记帧（`PerfProvider.uiPaused`）
- 面板一打开就把采集挂起，只保留面板关闭期间的数据 —— 那才是用户真正操作自己页面的时段。
- 订阅关系走 `PrismPanelState` 的静态回调，而不是 `PerfPanel` 反向 import `PerfProvider`：
  `PrismState → PrismPanelState → PerfProvider → PrismState` 会成环，用订阅把依赖方向掰成单向。
- `start()` 里立即对齐一次（点「开始测帧率」时面板必然是打开的，不等事件也能拿到正确初值）。

#### 二、恢复后的第一帧只重建基准，不追加（`discardNextDelta`）
- 直接 `push` 的话，暂停期间的几十秒会被算成一个巨大的间隔 → 一个假的"最慢帧"。
- 改为**改写窗口最后一帧的时间戳**作为新基准，而不是追加新帧。这样既不留假间隔，也不丢已有的历史。

#### 三、关面板后 300ms 过渡期丢弃（`RESUME_SKIP_MS`）
- `discardNextDelta` 只处理了恢复的第一帧。实测继续跑下去仍有残留：遮罩消失与宿主全屏重绘不是一帧就结束的，
  第 2、3 帧的开销依然偏大，实测能凑出「最慢帧 67.5ms、卡顿率 19.7 ms/s」。
- 以恢复的第一帧为时间原点，往后 300ms（60Hz 下约 18 帧）的帧一律不入窗口。占 150 帧窗口的 12%，代价可接受。
- **实测对比**（同一操作：关面板 → 上下各滑一轮 → 重开面板）：

  | | 最慢帧 | 卡顿率(官方) | 结论 |
  |---|---|---|---|
  | 不打补丁 | 67.5ms | 19.7 ms/s（红） | 工具自身开销混入 |
  | 三段处理后 | 16.9ms（正好一整帧） | 0 ms/s | 只剩用户的真实帧 |

#### 四、数据不变不重绘（`version` 版本号）
- `PerfProvider` 维护一个 `version`，每个状态变更点（start / stop / sampleOnce / startAuto / stopAuto /
  sampleInPool / resetWindow / setUiPaused）统一 `bump()` 一次。
- `PerfPanel` 的定时器从直接 `refresh()` 改为 `tick()`：先比版本号，没变就一次整数比较后 return，
  不碰任何 `@State`，也就不会触发重绘。
- 面板开着但没有新数据（例如帧率采集中、还没到下一个 10s 采样点）时，一次重绘都不发生。

#### 五、面板口径提示
- FPS 区加一行说明：有数据时「上面是上次关面板期间的数据 · 面板打开期间的帧不计入」；
  无数据时「面板打开期间不计入 · 关掉面板操作应用，再回来查看」。
- 底部补一句：帧率只统计面板关闭期间，内存趋势不受影响（内存是定时采样，与面板开合无关）。
- 不加这行说明的话，「面板打开时 FPS 数字不动」会被当成 bug。

#### 六、`PerfSnapshot` 新增 `uiPaused: boolean`
- 面板据此切换提示文案与空态展示。

### 2026-12-24 内存指标口径修正：弃用 getNativeHeapSize，PSS 标注含 Swap
- **「Native」格换成「独占内存」**（技术名 Private Dirty）。原实现用 `hidebug.getNativeHeapSize()`，实测在 API 26 模拟器上
  **恒返回 0**，而同期 `hidumper --mem` 的 native heap PSS 是 34MB —— 面板显示 0 会让开发者
  以为应用没有 native 内存占用，属于**错误数据而非缺失数据**。
  该接口的官方定义是 `mallinfo` 的 `uordblks + fordblks`（分配器记账，虚拟地址空间层面），
  与 PSS 不同源、不可并列；且鸿蒙的 native 分配器是 jemalloc 而非 glibc malloc，
  这个兼容层在当前环境拿不到有效值。换成 `getPrivateDirty()`（读 `smaps_rollup` 的 `Private_Dirty`），
  同源、可靠、能真正回答「这个进程独占了多少」。
- **PSS 标签改为「PSS(含Swap)」**。`getPss()` 的官方实现是读 `smaps_rollup` 的 **Pss + SwapPss**
  并求和，返回的本来就是 TotalPSS。只标「PSS」会和 hidumper / DevEco Profiler 的 PSS 列差约 2%，
  低内存机型上 SwapPss 更大，容易被误当成 bug。
- **三项口径对 hidumper 实测核对**（API 26 模拟器，同进程）：
  ① PSS 93351KB vs hidumper `92253(PSS) + 2186(SwapPss)` = 94439KB，差 1.1%（两次读取的瞬时波动）；
  ② 独占内存 45592KB vs hidumper `Private Dirty 45900KB`，差 0.67%，同源验证成立；
  ③ 显存两边都是 0（模拟器 GL/Graph 均为 0，显示 0 是正确的，不是采集失败）。
- **字段重命名**：`PerfSnapshot.nativeMb` → `privateDirtyMb`，`PerfTask` 回传数组第 2 项单位从 bytes 改为 KB
  （三个内存接口原生单位统一为 KB），删掉 `bytesToMb()` 与 `BYTES_PER_MB`。
- **面板底部补口径说明**：PSS(含Swap) = 系统统计的总占用（含共享库分摊）；
  独占内存 = 本进程私有部分（Private Dirty），涨了基本就是自己的问题；显存 = graph + gl。
- **标签用「独占内存」而不是「私有脏」**。后者是 Private Dirty 的直译，不查资料看不懂。
- **自动采样间隔 5s → 10s**。`getCpuUsage()` 依赖 hiview 每 10 秒刷新一次的缓存基准
  （官方实现说明），采样比刷新快就有一半的点读到同一个值，曲线虚高平滑、短时 CPU 尖峰被吃掉。
  对齐到 10 秒后每个点都是新数据。趋势条同步从 40 点扩到 **60 点**，保持 ≈10 分钟历史。
- **性能面板三个按钮文案重写**。原来「开始采集」与「自动采样」都含"采集/采样"，看不出各管什么。
  改为自带对象的动宾结构：

  | 原文案 | 新文案 | 管什么 |
  |---|---|---|
  | 开始采集 / 停止采集 | 开始测帧率 / 停止测帧率 | FPS、卡顿、丢帧 |
  | 抓内存快照 | 抓内存快照（不变） | 内存四项，抓一次 |
  | 自动采样 / 停止自动采样 | 自动采内存 / 停止采内存 | PSS、CPU 趋势 |

  状态行「未采集」改为「未开始」，与按钮语义对齐。

### 2026-12-24 移除球内 FPS，指标收敛到性能面板
- **球内不再显示任何实时数值**，收起态就是一个 `P` 圆形标识。
  指标统一归到性能面板：用户主动打开、主动点「开始采集」，才承担采集开销。
- **移除 `captureOnStart` 配置**。它是球内 FPS 的唯一消费方，去掉显示后继续默认 `true`
  就等于「一直在采帧、却没有地方看」——纯开销无收益，也直接违背 `PerfPanel` 头部注释里
  「默认不采集，切到这个 tab 不代表用户同意承担采集开销」的承诺。两者必须一致，且后者是对的。
- **移除 `Prism.startCapture()` / `captureStarted`**，帧率采集回到面板内手动控制。
- **移除 `PerfProvider.isIdle()`**。它唯一的调用方是球内读数。
  顺带消掉一个 P0：`onFrame` 存的是 `frameTimeInNano/1e6`（CLOCK_MONOTONIC，自开机算），
  而 `isIdle()` 用 `Date.now()`（epoch）去减，差值恒为 1.7e12 量级，永远大于 1s 阈值，
  **实际恒返回 true**——球内数字虽然算得对（`snapshot()` 靠帧间差值），但颜色分级与冻结判定一次都没生效过。
  详见 `docs/review-2026-12-24-core.md` P0-1。
- **窗口尺寸适配保留**：`PrismState` 的 `windowSizeChange` 监听、`PrismPanelState` 的
  `ScreenSize` 广播与 `FloatContainer` 的夹取逻辑是球定位的一部分，与 FPS 无关，全部保留。

### 2026-12-24 常驻 FPS 与窗口适配
- **新增 `captureOnStart` 配置（默认 true）**：初始化完成即启动帧率采集，悬浮球上直接显示实时帧率。
  与 `modules.perf` 是两个概念——前者是轻量的帧率仪表（回调里只压一个时间戳），
  后者是性能面板那套内存/CPU/丢帧的重活。球上没数字，常驻就没有意义，所以默认开。
- **采集启动点从面板挪到 `Prism.init`**：原先是 `PerfPanel.toggle()` 手动开，面板一关就停，
  不可能常驻。现在在浮层挂载成功（UIContext 确定就绪）后由 `Prism.startCapture()` 启动一次，
  用 `captureStarted` 单独记账，不跟着面板 show/hide 反复启停
- **球内读数**：帧率 + `FPS` 小标，低于 30 红、低于 50 橙、其余绿。
  数据源直接用 `snapshot()`，与性能面板同源——两处读数不一致（球上 45、面板里 56）比没有读数更糟
- **静止态改为冻结压暗**：页面静止时 FrameCallback 根本不回调，最初设计是显示 `--`，
  实测体验是错的——一个不动的页面会长期挂着 `--`，用户第一反应是工具没工作。
  改为保留最后读数并压暗（不透明度 0.5、颜色 `#8A9099`），明确表示「历史值，当前无新帧」。
  只有从未采到任何帧才显示 `--`
- **刷新间隔 1s → 500ms**：一次交互（拖一下、点个按钮）往往只有几百毫秒，1 秒采样很容易整个跳过
- **窗口尺寸变化适配**：`PrismState` 统一监听 `windowSizeChange`，经 `PrismPanelState` 广播给浮层，
  重算屏幕尺寸后把球夹回可视区。用 `windowRect` 而不是 display 尺寸——分屏时窗口只是屏幕的一部分，
  按整屏算会把球推到窗口外。这条路同时解决了旋转、折叠屏展开、分屏三个场景
- **依赖方向处理**：窗口监听放在 `PrismState` 而不是浮层内，因为 `FloatContainer` 已依赖 `PrismPanelState`，
  再 import `PrismState` 会形成 `PrismState → FloatContainer → PrismState` 的循环
- **实测记录（API 26 模拟器）**：
  ① 启动日志确认 `性能采样已启动（FrameCallback，不干预帧率策略）` + `帧回调链已打通`；
  ② 性能面板读数 FPS 56.2 / 150 帧 / 窗口 2650ms，与球内读数一致；
  ③ 静止态球显示压暗的 `58`，拖动中变为 `59`；
  ④ 拖动 + 吸附 + 展开 + 遮罩收回 + 逃生阀卸载全部正常
- **排查记录（避免以后重蹈）**：球长时间显示 `--` 时先加了一次诊断日志，输出
  `running=true fps=55.5 frames=150 idle=true`，才定位到不是读数算错、而是静止判定正确触发了 `--` 分支。
  性能工具里「读数不对」最容易被误判成计算 bug，实际往往是采集语义（静止不出帧）与展示策略没对齐

### 2026-12-24 悬浮球：dialog 方案上机实测失败，回退 overlay 并补齐拖动吸附
- **结论先行**：`promptAction.openCustomDialog` 方案在实测中被否决，挂载机制回到 `OverlayManager.addComponentContent`。
  坐标系的好看程度不值这个代价。
- **否决理由（实测证据，非推测）**：dialog 是全屏图层，把宿主所有触摸全部吞掉。
  点击宿主按钮完全没有响应，宿主侧 `onClick` 的日志一条都不打印。
  `isModal:false` 只去掉模态遮罩，不解决分层穿透；根节点挂 `HitTestMode.None` 也无效——
  该模式只作用于**同一节点树的兄弟节点**，管不到 dialog 图层下面的页面。
- **@abner/debug 为什么不受影响**：它的浮动卡片本来就允许盖住宿主（常驻显示日志与性能），
  用户处在「调试态」时被挡住是可接受的。Prism 的球收起时必须让宿主完全可用，要求比它严格，
  照抄不成立。触摸范围的保证优先于坐标系的好看：overlay 根节点有多大腿就拦多大，这是引擎级保证。
- **保留 dialog 方案的成果**：拖动与吸附两个交互原样移植到 overlay 上。
  拖动之所以不再被「相对居中偏移」恶心，是因为拖动是**增量**操作（`vpX += event.offsetX`），
  只关心位移、不关心原点在哪。内部状态统一用 vp 屏幕坐标，渲染时由 `posX()/posY()`
  减去居中偏移 `(屏宽px - 球px)/2` 再转 px 字符串。
- **新增悬浮球交互**：`PanGesture`（distance 4vp，与 onClick 共存）、拖动时放大 1.08 倍反馈、
  边界按屏幕尺寸夹取、松手就近左右吸附（`animateTo` 180ms `FastOutSlowIn`），纵向保持用户拖到的高度
- **修复 `disable()` 后无法再次唤起**：`PrismState.reset()` 原先把 `windowStage` / `uiContext` / `context` 一并清空,
  导致重新 `init()` 时存在 UIContext 取不到的时序空窗。改为只卸载浮层，宿主 window 引用保留。
  注意 `disable()` 仍是**终态**：它会把 `inited` 置 false，`show()/toggle()` 之后一律拒绝执行，
  恢复必须重新走 `init(context, windowStage)`。这是逃生阀应有的语义，不是缺陷
- **修复球的命中区只有文字大小**：`Text('P')` 未显式给尺寸时 bounds 仅 36×66px（文字自身大小），
  而 `gesture` / `onClick` 都挂在它上面，等于可点可拖区只有字符那么大，实际点不中。
  给 Text 撑满 `100%` 并承接背景色与圆角后，实测 bounds 恢复 168×168px
- **修复视图树自我过滤对 overlay 失效**：经 `wrapBuilder` + `ComponentContent` 构建后，
  结构体名 `FloatPanelHost` 不进 inspector 树，树里只剩 `overlay → BuilderProxyNode → Stack`，
  `ViewProvider.containsSelf` 认不出来，导致 Prism 把自身子树算进节点数（实测 61 个节点）。
  给根节点打 `.id('prism_float_root')`，靠 `prism_` 前缀命中后整棵 overlay 被排除，实测降到 13 个节点
- **实测记录（API 26 模拟器，1280×2832px / density 3.5 / 366×809vp）**：
  ① 初始右下角定位正确（球 `[1056,2459][1224,2627]`，168×168px）；
  ② 拖动跟手，`swipe 1141 2524 → 300 1600` 后球 `[56,1537][224,1705]`，左边缘 56px 恰为 16vp 的 `BALL_MARGIN_VP`，吸附精确；
  ③ 点击球展开面板正常，点遮罩收起正常；
  ④ **穿透正常**：点宿主「逃生阀 · Prism.disable()」后日志出现 `[Sample] 已调用 Prism.disable()` 与 `[Prism] HTTP 全局拦截器已停用并释放`，球消失、宿主恢复；
  ⑤ 视图树 13 节点 / 深度 3 / 耗时 4ms，无自身节点污染
- **已知代价（未修）**：`screenWvp/screenHvp` 在 `aboutToAppear` 时取一次，旋转/折叠屏展开/分屏后不重算，
  球可能落到可视区外，需要监听窗口尺寸变化后重新夹取

### 2026-12-24 审计修复
- **确认交互方案**：常驻悬浮球保留（v1.4 方案），修正 `FloatContainer.ets` 里「摇一摇唤起已移除（用户要求）」的表述
- **第二道闸改为全工程递归扫描**：`scripts/prism-guard-core.js` 不再只扫三个硬编码路径（其中 `sample/oh-package.json5` 是照本仓库结构写死的，宿主把依赖写在 `entry/` 下必然漏检）。改为遍历所有 `oh-package.json5` / `oh-package-lock.json5`，跳过 `oh_modules`、`node_modules`、`build`、`.hvigor`、`.idea` 等目录，深度上限 12 层、清单文件上限 20000 个
- **消除主包自身的误判**：匹配规则改为「引号包裹的 `@prism/ohos` 后紧跟冒号」的依赖 key 形式，并先剔除 `name` 字段——主 HAR 的 `oh-package.json5` 里 `name` 就是 `@prism/ohos`，不剔除会让 Prism 自己无法打 release
- **扫描不到清单一律失败**：hvigor 插件与 CLI 都新增 `scanned === 0` 判定并直接报错，不再静默放行。路径指错时闸门失效是这道防线最危险的失败形态
- **sample 权限清理**：删除 `sample` 的 `ohos.permission.ACCELEROMETER` 与 `reason_accelerometer` 文案（v1.4 只删了 HAR 的，示例工程漏删）；`README.md` 权限边界段同步更正为「HAR 自身不声明任何权限」
- **修复 `maxConsecutiveDropped` 恒等于总丢帧数**：`PerfProvider` 里 `consecutive` 只累加、遇不丢帧的间隔从不归零，导致「最大连续丢帧」始终等于 `droppedFrames`（v1.5 实测数据「丢帧 5 / 最大连续丢帧 5」正是这个 bug 的指纹）。改为遇 `dropped === 0` 归零
- 常量 `MIN_SAMPLES_FOR_MODE` 更名 `MIN_SAMPLES_FOR_BASE`；注释里「与官方众数口径等价」更正为实际实现的中位数口径
- 验证记录：debug `assembleHap` 通过；`assembleHar` 产出的 HAR 包内 `module.json` 无任何权限声明、无 `ShakeDetector` 残留；release `assembleHap` 被 `prism@CheckRelease` 拦下并打印准确的依赖文件路径；CLI 五个用例（工程根 / 子模块 / 空目录 / 宿主 entry 依赖 / 仅 no-op）结果符合预期

#### P0 · 零干扰、三道闸与逃生阀
- 面板开合状态改为模块内 `PrismPanelState` 发布订阅，彻底移除对宿主 `AppStorage.set()` 与 `@StorageLink` 的依赖
- `Prism.disable()` / `destroy()` 补齐停机链路：停止 `displaySync` 与 TaskPool 自动采样、清空网络缓冲、取消挂载重试定时器、删除崩溃落盘文件、卸载浮层并释放 `ComponentContent` 引用；`PerfProvider` 增加 epoch 作废在途采样结果
- `PrismGuard` 在无法读取 `bundleInfo` 时由「保守放行」改为拒绝初始化，关闭 release 漏出的后门
- 第二道闸接入 hvigor 生命周期：新增 `prism@CheckRelease` 前置任务；`scripts/check-prism.js` 支持 `--root <宿主目录>` 并与插件共用 `prism-guard-core.js`
- `@prism/ohos-no-op` 与 `@prism/ohos` 公开 API 完全对齐（`init(context, windowStage, options)` 签名、7 个导出符号、版本号 1.0.0），`PrismNet.request` 纯透传
- 权限表述更正：HAR 零权限（v1.4 移除摇一摇后不再声明 `ohos.permission.ACCELEROMETER`）
- 模块名与工程根目录名冲突修复：主 HAR 模块与目录统一为 `prism_har`

#### P1 · 功能与数据正确性
- 性能统计口径：最慢帧与卡顿帧数由累计值改为基于 150 帧滑动窗口重算，旧卡顿随窗口滑出自动衰减
- 网络面板订阅 `NetStore` 实时刷新，并按记录 `id` 保持详情选中；`NetStore` 增加 200 万字符总预算，超出后淘汰最旧记录
- `PrismNet` 增加 Content-Type 二进制分档（图片/音视频/压缩包/protobuf 只记长度）、无分配 UTF-8 字节扫描与码点边界截断、2MB 扫描上限、直接读取响应头对象
- 视图树自我过滤仅排除含 Prism 自身节点的 overlay，不再误伤宿主 Overlay；统计前排除避免污染 `maxDepth`/`maxChildren`；增加 64 层递归保护
- `DbProvider` 只扫描 `<databaseDir>/rdb`、打开前校验文件存在以防创建空库、按 S1→S4 尝试 `securityLevel`、转义表名与夹取分页参数、`finally` 关闭所有 `ResultSet`

#### P2 · 工程化与模拟器验证
- hvigor 插件修正：`prism@CheckRelease` 改挂到拥有 `assembleHap` 的入口模块节点（原挂根节点导致 `postDependency not found` 静默跳过），release 实测拦截生效；检测根目录取根节点路径
- `Logger.warn/error` 不再把 `undefined` 当第二实参透传，消除日志末尾多余的 `undefined`
- sample 病人 2 启用 10 万行分批建表；大表已存在时同步进度，避免误显 `0/100000`
- 补齐 `LICENSE`（Apache-2.0）、`CHANGELOG.md`，清理过时文档与注释
- API 23 模拟器 hdc + uitest 全项验证通过：零干扰、网络实时刷新与零 hook、性能滑动窗口、视图自我过滤、DbProvider 只读与 10000+ 深分页、10 万行生成、崩溃落盘、release 第二道闸

### 功能落地归档

下面五节不是按日期切的版本条目，而是几件事的演进过程，按时间正序读。

#### 零侵入网络监控（API 24+）
- 新增 `prism_har/src/main/cpp/prism_net_interceptor.cpp` + `CMakeLists.txt` + `libprism_net.so` 类型声明，编译产出 arm64-v8a / x86_64 双架构
- 运行时 `dlopen("libhttp_interceptor.so")` 动态解析，不形成 DT_NEEDED；API < 24 优雅降级，不因缺库影响宿主启动
- 注册 `OH_Http_AddReadOnlyInterceptor`（`OH_STAGE_RESPONSE` / `OH_TYPE_READ_ONLY`，独立 groupId），`napi_threadsafe_function` 回传 ArkTS，覆盖 `@ohos.net.http`、`net_http.h`、`rcp`、`@ohos.request.cacheDownload`
- 新增 `PrismNetInterceptor` 桥接与 `PrismNet.recordGlobal()`，接入 `Prism.init()` / `Prism.disable()`；主包与 no-op 包导出 API 对齐
- 实测：原生 `http.createHttp()` 404 自动捕获（响应头、577B 响应体、4624ms），宿主零改动；`OH_STAGE_REQUEST` 探测返回 401，URL/method 系统不提供；`Prism.disable()` 后停止捕获且请求正常
- `PrismNet.request` 保留为 API < 24 的兼容入口；sample 按钮文案同步更新并新增逃生阀按钮

#### API 12–23 零侵入兜底实验（结论：不可行）
- 新增 native 层 `probePatchHttp` / `patchHttp` / `restoreHttp`：`napi_load_module("@ohos.net.http")` 后尝试替换模块对象的 `createHttp` 导出并包装实例 `request` 方法，命中事件经 threadsafe function 携带原始 promise 回传，ArkTS 挂第二订阅者旁路记录
- 实验证据（模拟器实测）：ArkTS 层 monkey-patch 被 `arkts-no-ns-as-obj` / `arkts-limited-stdlib` 编译期拒绝；native 层属性替换抛 `TypeError: Cannot assign to read only property`，探测输出 `loadOk=true getCreateHttp=true setOk=false verified=false`——**模块命名空间导出是引擎级只读，API 12–23 逐请求明细零侵入不可行**
- `probePatchHttp` 做成运行期能力探测：清理 pending exception、干净返回布尔结果、探测后还原；`PrismNetInterceptor.start()` 启动时输出探测日志，命名空间可写的设备上 patch 路径自动启用，否则静默降级
- `PrismNet` 新增 `recordFromPatch` / `recordPatchError` 供 patch 路径复用记录逻辑；`PrismInterceptorStatus` 增加 `patched` 字段（no-op 包同步对齐）

#### 方向修正：删除 PrismNet，零侵入分层监测
- **删除 `PrismNet` 显式包装入口**（主包 / no-op 包 / sample 病人 4/5）：它要求宿主把 `http.request` 改成 `PrismNet.request`，与零侵入目标根本矛盾。网络模块不再有任何需要改宿主代码的入口，sample 的网络按钮全部改为原生 `http.createHttp()` 直连
- 记录逻辑收进内部 `PrismNetCapture`（原 PrismNet 的预览/分档/截断工具函数迁移）；NetPanel 空状态文案同步更新
- **新增 API 26+ request 阶段 URL 观测**：`OH_Http_AddWritableInterceptor`（`OH_STAGE_REQUEST`，仅观测不改包——不写 `isModified`、返回 `OH_CONTINUE`），捕获 URL / method / 请求头 / 请求体；请求事件入 pending 队列（容量 32），响应事件按 FIFO 关联补全 URL，关联不上退化为「系统未提供 URL」（宁缺毋错）。待 API 26 真机验证
- **实证：失败请求也能零侵入捕获**——原生直连 DNS 失败（2300006）同样走 response 阶段回调，记录为 status=0 / 空体，面板显示「请求失败（DNS/连接/超时等；系统未提供错误详情）」；失败记录日志全量可见
- API 12–23 逐请求明细正式放弃（引擎级封死实验结论不变），`patchHttp` 兜底仅保留运行期探测；能力矩阵更新为 API 26+ 全量 / API 24–25 响应侧 / API 12–23 不监测
- API 26 模拟器实测（v1.3 全部新能力）：request 阶段 URL 观测生效（成功/失败记录面板均显示完整 URL，失败请求连接拒绝前 request 阶段同样回调）；附带发现 API 26 运行时 `@ohos.net.http` 命名空间可写（`setOk=true verified=true`），与 API 24 的引擎级只读结论不同

#### 交互改造：常驻悬浮球，移除摇一摇
- **面板唤起改为常驻悬浮球**：init 后 48vp 悬浮球（深色圆 + "P" 标识）常驻宿主界面右下角，点击展开全屏面板，点遮罩收回（球保留）；`Prism.show()/hide()/toggle()` 代码入口保留
- **推翻 v0.2「位置不可控」结论（附录 C10）**：复测发现 OverlayManager 的 `position` 是相对居中位置的偏移，且 **number 参数单位是 vp 而非 px**——当年定位失败飞出屏幕被裁的真凶是单位混淆；改用 `${px}px` 字符串后右下角定位成立。球大小根节点 = 触摸拦截范围恰好只有球那一块
- **移除摇一摇**：删除 `ShakeDetector` 与 `PrismOptions.shakeToOpen`（no-op 包同步对齐），删除 HAR 的 `ohos.permission.ACCELEROMETER` 权限声明与理由文案——**Prism 恢复零权限**
- `Prism.onForeground()/onBackground()` 保留空实现兼容宿主调用；逃生阀 `disable()` 实测球一并消失、零残留
- API 26 模拟器实测：球常驻右下角、点击展开、遮罩收回、宿主页面球外区域可正常点击、零侵入网络捕获不受影响

#### 性能口径对齐官方（DevEco Profiler Frame 模板 +《帧率》体验标准）
- **帧率采集弃用 `displaySync`，改走官方推荐的 `UIContext.postFrameCallback`（FrameCallback）**：`displaySync` 会主动申请帧率策略（观察者效应，可能把被测应用帧率锁到 expected 值），FrameCallback 只观察不干预；`onFrame(frameTimeInNano)` 纳秒时间戳 + 自己续帖（postFrameCallback 只跑一帧，无 cancel API，停止 = 不续帖）。修复 `start()` 里「先发帖后置 running」的顺序 bug——首次 `repost()` 被 running 闸门拦掉，帧窗口恒为空
- **帧预算动态化**：基准周期取 150 帧窗口内有效间隔（排除 ≥1s 空闲间隙）的中位数，1ms 桶量化，样本 <10 退化 16.7ms——自动适配 60/90/120Hz 与 LTPO，不再硬编码 16.7ms
- **新增官方丢帧口径**：`dropped ≈ max(0, floor(Δt/基准) − 1)`，含窗口丢帧总数与最大连续丢帧数
- **卡顿率补官方 ms/s 口径**：每秒卡顿时长 = Σmax(0, Δt−基准) / 窗口秒数，官方《帧率》滑动红线 ≤5ms/s；修正「官方 5% 红线」错误注释（官方红线是 5ms/s 不是 5%），百分比口径保留做参考
- FPS 按有效渲染时长计算（空闲间隙不稀释）；≥1s 间隔按非连续渲染段跳过（页面静止 / 切后台不计入）
- PerfPanel 更新为 4 行指标布局，新增丢帧数 / 最大连续丢帧 / 卡顿率(官方) 三个 Cell
- API 26 模拟器实测：静止页 FPS 58.5 + 官方口径 13.2 ms/s（数值自洽），滑动后最慢帧 101.3ms / 丢帧 5 帧 / 最大连续丢帧 5，指标对交互敏感；90/120Hz 动态基准待真机验证

## 里程碑：1.0.0 之前的七周（W1–W7）

- 七个诊断模块全部落地：视图、数据、文件、崩溃、性能、网络、系统
- 三道闸：运行期 `appInfo.debug` 自毁、构建期依赖检查、no-op 空实现兜底
- 摇一摇唤起 + 关闭态 1vp 零拦截面板；网络旁路包装器 `PrismNet.request` 异常不经过 Prism
- 关键实测结论：RDB 表浏览用异步接口 + `LIMIT` 即可（context 不可跨线程）；内存/CPU 自动采样走 TaskPool 且间隔 5s
