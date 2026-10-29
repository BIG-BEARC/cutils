# 日志查看器（悬浮球 + 面板）设计方案

> 状态：已实施（0.5.0，2026-10-27 落工作区待提交；实施计划见 docs/superpowers/plans/2026-10-27-log-viewer.md，三轮评审全文见 docs/评审-plan-log-viewer.md） · 关联需求：log_collector 随时查看日志 · 面向对象：cutils 维护者与下游宿主接入者

## 1 目标与范围

**要解决**：在 Android / iOS / Windows / macOS 四平台的 App 内，通过统一悬浮球随时唤出日志面板，查看 Dart 层全量日志（控制台输出、异常、网络请求、路由跳转），观感对标 talker（级别配色、结构化卡片）。

**不做什么**：

- native 侧日志（Android `Log.d` / iOS `NSLog` 等）自动采集——机制上 Dart 层拿不到；仅预留 EventChannel 上报协议位（文档说明），本期不实现
- `FileLogOutput` / `NetworkLogOutput` 占位类的实现（维持现状）
- README 架构图与源码不符处（`FileLogInterceptor` 实际不存在）的修正——范围外已记录，另行处理
- cutils 本体不引入任何新第三方依赖（example 演示用 dio，2026-10-27 已获需求方授权）
- 面板仅深色主题（日志工具惯例）；浅色适配不做

**老行为变更清单**：

| 变更 | 性质 | 版本影响 |
|---|---|---|
| `LogSource` 枚举新增 `route` 值 | 纯新增；既有序列化用 `orElse` 回退（[log_entry.dart:151-156](../../../lib/log_collector/log_entry.dart)），兼容 | 升 0.5.0 |
| `LogCollectorHelper` 新增 `network()` 打点方法 | 纯新增 | 同上 |
| `log_collector_export.dart` 导出面扩大（viewer 系列） | 纯新增 | 同上 |
| 不调用新 API 的下游零感知、零行为变化 | — | — |

## 2 核心决策

- **D1 自建查看器，数据接 `log_collector` 现有管线** ✅ 亲验：`getAllLogs(startTime/endTime/level/tag)` 查询（[log_collector.dart:216-229](../../../lib/log_collector/log_collector.dart)）、`addOutput` 插件点（[log_collector.dart:194](../../../lib/log_collector/log_collector.dart)）、内存存储均现成。
- **D2 悬浮球四平台统一 Overlay 实现**：可拖拽、吸边停靠、点击开面板；**配置开关默认关**——不调用 `attachViewer()` 即无球，生产包默认行为不变。
- **D3 视觉规格对标 talker、代码自写**：级别配色为行业惯例（Android Logcat 同语义配色），抄规格不搬码，规避 MIT 版权头义务与 fork 维护负担。
- **D4 网络日志只加统一打点方法**：`LogCollectorHelper.network()` 固定 `extra` 字段结构（面板卡片契约）；级别由 `statusCode` 自动推导（null/5xx→error、4xx→warning、其余→info），异常场景可显式传 `level` 覆盖——取代单 `isError` bool（评审指出其表达不了三档语义）；另带可选 `tag`（默认 `'network'`）与 `error` / `stackTrace` 透传进 `LogEntry` 同名字段（r2-#14）；dio 适配器放 example 供抄走（已裁：example 新增 dio，§9-2），cutils 本体不依赖 dio——HTTP 库可替换，换库只换适配器。
- **D5 路由日志用 Flutter 原生 `NavigatorObserver`**：`RouteLogObserver` 零第三方依赖；原生 Navigator 直接挂，go_router / auto_route 属**机制兼容预期（NavigatorObserver 为 Flutter 原生接口）——未实测**（r2-#2 降级表述）；验收只测 example 实际接入的路由形态，README 同口径标注。
- **D6 面板实时刷新走 `LogOutput` 插件点**：新增 `ViewerBridgeOutput extends LogOutput`，把条目转广播 `Stream` 给面板监听——零核心改动；`isConsole` 保持 `false`，`suppressConsole` 条目仍进面板（留档可见，符合其语义）。
- **D7 面板数据源取 `getAllLogs` 全语义（内存 + 文件，含重启前历史——现场排查的核心价值），装配层合并去重；窗口/阈值过滤在装配层、关键词搜索在面板本地** ✅ 亲验：`enableFileStorage` 默认 `true`（[log_collector_helper.dart:25](../../../lib/log_collector/log_collector_helper.dart)），`store` 内存+文件双写（[log_storage.dart:113-124](../../../lib/log_collector/log_storage.dart)）、`getLogs` 合并**无去重**（:244-268）——故 viewer 侧**数据装配层**负责：① 稳定键去重（timestamp+level+tag+message+**source**，r3-#4）；② 默认时间窗最近 1 小时（可切「全部」，用户自担耗时）——收窄的是**保留条目数**，磁盘读盘与逐行解码量为文件全量、属已知代价（§8）；③ 级别过滤为**阈值 ≥ 所选级别**。（r2-#1 裁决装配层合并去重；原修订「文件条目只补内存覆盖不到区间」**r3-#1 撤回**——装配层无从区分条目来源，该优化在不动存储 API 约束下无实现路径，按日期文件粒度跳过留作存储层后续迭代项）不动存储查询 API——规避 `getLogs(level:)` 等值过滤非范围的局限。
- **D8 悬浮球与面板经宿主 `navigatorKey` 挂载**：`attachViewer(navigatorKey:)` 必传（MaterialApp / GoRouter 均有该属性），球以 `OverlayEntry` 插入根 Overlay，面板以全屏路由 push；面板路由名固定常量 `cutils_log_viewer`，`RouteLogObserver` 默认忽略该路由（防查看器写查看器日志的自指回路）。**调用时序**：`runApp` 之后调用；首帧前 `currentState` 为 null，attach 内部对 overlay 未就绪延迟处理（不抛错、不静默丢球）（r2-#13）。**`LogViewerController` 最小职责面** = attach / detach / showBall / hideBall——detach 移除 OverlayEntry，release 关球有口子。
- **D9 验收平台矩阵**：example 实测 Android + Windows/macOS 本机其一；iOS 与另一桌面端以「纯 Flutter 无平台分支 + 矩阵说明」覆盖，不冒充实测。（2026-10-27 需求方已裁：接受矩阵覆盖）

## 3 现状

| 能力 | 现状 | 依据 |
|---|---|---|
| debugPrint / 异常拦截 | ✅ 已有 | [log_interceptor.dart](../../../lib/log_collector/log_interceptor.dart) 仅 `DebugPrintInterceptor`（:57）、`ExceptionInterceptor`（:93）两个具体类 |
| 网络日志 | ❌ `LogSource.network` 枚举值预留，无拦截器 / 打点方法 | [log_entry.dart:43-44](../../../lib/log_collector/log_entry.dart) |
| 路由日志 | ❌ 无枚举值、无 observer | 同上 |
| 存储 / 查询 / 导出 | ✅ 内存 + 文件轮转 + 条件查询 + 导出 | [log_collector.dart:216-249](../../../lib/log_collector/log_collector.dart) |
| 面板实时刷新 | ❌ 无通知机制，仅输出器分发 | [log_collector.dart:154-191](../../../lib/log_collector/log_collector.dart) |
| 查看 UI | ❌ 无 | — |

`LogEntry` 字段（[log_entry.dart:51-102](../../../lib/log_collector/log_entry.dart)）：`level / message / tag / source / timestamp / stackTrace / error / extra / threadId / suppressConsole`——面板卡片所需字段齐备，`extra` 承载网络卡结构化数据。

## 3.5 行业基线对标

| 维度 | talker 5.2.0（pub.dev 实查） | ume 2.0.9（pub.dev 实查） | 本方案 |
|---|---|---|---|
| 查看形态 | TalkerScreen 页面，无悬浮入口 | 悬浮球随时唤出 | 悬浮球 + 面板（取两者长） |
| 平台 | 六平台声明 | 仅 Android/iOS（VM Service，官方不建议生产用） | 四平台纯 Flutter，全支持 |
| 网络日志 | dio/http/bloc 等官方拦截器生态 | Channel Monitor（看 channel 流量非 native 日志） | 统一打点方法 + example dio 适配器 |
| 数据持久 | 内存 history，落盘自写 Observer | 无日志管线 | 文件轮转 + 保留期 + 查询导出（既有） |
| 级别配色 | 有 | — | 对标 Logcat 同语义配色（行业惯例） |

## 4 目标方案

### 候选对比（对话已裁：自建）

| 候选 | 结论 | 一句话理由 |
|---|---|---|
| A 自建（本方案） | ✅ 采纳 | 数据层现成、一套系统、零新依赖、四平台 |
| B 引入 talker_flutter | 否决 | 双日志系统、history 重启丢与文件留档撕裂、下游被动背依赖 |
| C 本仓数据喂 talker UI | 否决 | 依赖只为显示、history 与真实存储不同步、接缝维护 |
| D ume | 否决 | 仅移动端 + debug 定位，桌面不可用 |

### 组件职责表（新增文件）

| 文件 | 职责 |
|---|---|
| `lib/log_collector/view/log_viewer.dart` | `attachViewer()` 挂载入口、悬浮球 widget（拖拽 / 吸边 / 点击）、`LogViewerController`（attach / detach / showBall / hideBall） |
| `lib/log_collector/view/log_viewer_data.dart` | 数据装配层：`getAllLogs` 拉取 + 稳定键去重 + 时间窗 / 阈值过滤（D7 落点，r2-#1 / r3-#1） |
| `lib/log_collector/view/log_viewer_panel.dart` | 面板页：工具栏（搜索 / 级别过滤 / 时间窗 / 导出）+ 虚拟化列表 + 详情展开；面板**只读 + 导出**，不设「清空」——现成 `clearLogs()` 连落盘留档一起删（[log_storage.dart:345](../../../lib/log_collector/log_storage.dart) 级语义），UI 一点即数据破坏面，不暴露给查看器 |
| `lib/log_collector/view/log_viewer_entry_tile.dart` | 条目卡片：级别配色、通用卡（tag / 消息 / 堆栈折叠）、网络专用卡、路由卡 |
| `lib/log_collector/view/log_viewer_theme.dart` | 视觉规格常量：级别颜色映射、卡片样式、面板配色 |
| `lib/log_collector/view/viewer_bridge_output.dart` | `ViewerBridgeOutput extends LogOutput` → 广播 `Stream<LogEntry>` |
| `lib/log_collector/route_log_observer.dart` | `RouteLogObserver extends NavigatorObserver`：didPush / didPop / didReplace / didRemove → `LogEntry`；匿名路由（`settings.name == null`）显示 `route.runtimeType`；默认忽略面板自身路由名 `cutils_log_viewer` |
| `example/lib/network_log_dio_adapter.dart` | dio `Interceptor` 示范：请求/响应/异常 → `LogCollectorHelper.network()`，宿主直接抄 |

修改文件：`log_collector_helper.dart`（+`network()`）、`log_collector_export.dart`（导出面）、`log_entry.dart`（`LogSource.route`）、example 主程序（挂球演示）。

> 新增文件一律沿用本仓惯例：`// Dart imports:` / `// Flutter imports:` 分组头注释 + `@Author: chuxiong` 作者文档块（宪法 §十六；r2-#18）。

### 网络日志 extra 字段契约（D4）

```dart
LogCollectorHelper.network({
  required String method,       // GET/POST/...
  required String url,
  int? statusCode,              // null = 请求未到达响应（连接失败 / 超时等）
  int? durationMs,
  String? requestSummary,       // 请求摘要（截断，防大 body 进日志）
  String? responseSummary,
  LogLevel? level,              // 显式覆盖（缺省按 statusCode 推导，见下）
  String tag = 'network',       // 条目 tag（r2-#14）
  Object? error,                // FAILED 场景异常对象 -> LogEntry.error
  StackTrace? stackTrace,       // -> LogEntry.stackTrace
});
// extra 恒六键（无值即 null，不缺省键；toJson/fromJson 往返保真）：
//   method / url / statusCode / durationMs / requestSummary / responseSummary（r2-#16）
// message 固定格式："GET /api/x -> 200 (128ms)"；无状态码："POST /api/y -> FAILED (<error 截断>)"，
// error 为 null 时括号缺省 'FAILED'（r3-#3）

// statusCode -> LogLevel 推导（显式 level 优先）：
//   null（未达响应）-> error    5xx -> error    4xx -> warning    2xx/3xx/其他 -> info
```

### 视觉规格表（D3）

| 级别 | 颜色 | 用途 |
|---|---|---|
| verbose | 灰 `#9E9E9E` | 徽章 / 消息着色 |
| debug | 蓝 `#64B5F6` | 同上 |
| info | 绿 `#81C784` | 同上 |
| warning | 琥珀 `#FFB74D` | 同上 |
| error | 红 `#E57373` | 同上 |
| fatal | 深红 `#D32F2F` | 同上 + 卡片左侧色条加粗 |

卡片结构：`HH:mm:ss.SSS` 时间 + 级别徽章 + tag 芯片 + 单行消息（点击展开：完整消息 / error / 堆栈（等宽折叠区）/ extra 键值行）。网络卡：method 徽章 + URL + 状态码（2xx 绿 / 4xx 琥珀 / 5xx 红 / null 灰）+ 耗时，展开显示请求/响应摘要。面板底色 `#1E1E1E` 深色。

### 数据流

```mermaid
sequenceDiagram
    participant Src as 来源(debugPrint/异常/打点/路由)
    participant C as LogCollector
    participant S as LogStorage(内存+文件)
    participant B as ViewerBridgeOutput
    participant P as 面板(悬浮球唤出)
    Src->>C: collect(LogEntry)
    C->>S: store（轮转/保留期）
    C->>B: output(entry)
    B-->>P: Stream 广播（节流合帧 200ms）
    P->>C: getAllLogs(时间窗) 首屏拉取（内存+文件，含重启前历史，异步 loading）
```

## 5 影响面

- **下游用户**：纯新增 API；`LogSource` 加值为唯一理论破坏点（下游 exhaustive `switch` 极罕见），升 0.5.0 + CHANGELOG 说明。导出面变化按**顶层 barrel 口径**计：viewer 系列经 `log_collector_export.dart` 自动进入 `package:cutils/cutils.dart` 公开表面（[cutils.dart:47](../../../lib/cutils.dart) 亲验），CHANGELOG 按此口径写（r2-#18）。
- **数据**：网络卡 `extra` 键结构即面板契约，进 README 文档化。
- **已有功能**：不调用 `attachViewer()` 则运行时行为零变化；`ViewerBridgeOutput` 走既有 `addOutput`，不改核心分发逻辑。
- **平台矩阵影响**：Android / iOS / Windows / macOS 全支持（纯 Flutter，无平台分支、无新平台依赖）；性能风险见 §8。

## 6 测试与验收

### 6.1 验收标准表

| # | 判据 | 证据等级 |
|---|---|---|
| 1 | `dart analyze` 零 warning、`flutter test` 全绿 | 构建证据 |
| 2 | 单测覆盖：`network()` 打点字段、`RouteLogObserver` 转条目、桥接输出转发 / suppressConsole 语义、面板过滤逻辑 | 测试环境证据 |
| 3 | example（Android 实测）：悬浮球显示 / 拖拽 / 点击开面板；面板可见 debugPrint / 异常 / 网络打点（演示路径随 §9-2 裁决）/ 路由四类日志且级别配色正确；搜索过滤生效；导出按钮产出文件 | 测试环境证据 |
| 4 | example（Windows 或 macOS 本机其一）：同上主路径 | 测试环境证据 |
| 5 | 不调用 `attachViewer()` 的接入方式下无悬浮球（生产行为不变） | 测试环境证据 |

### 6.2 自测用例表（自动化部分固化到 `test/log_collector/`）

| 用例 | 前置 | 步骤 | 预期 | 平台 |
|---|---|---|---|---|
| network 打点契约 | collector 初始化 | `network(...)` 全参（含 tag / error / stackTrace）+ 状态码 200/404/500/null 各一次 + 显式 `level` 覆盖一次 | extra **恒六键**（无值即 null）；推导 null/5xx→error、4xx→warning、2xx→info；显式 `level` 优先；tag 默认 'network'、error/stackTrace 落 LogEntry 同名字段 | 全 |
| RouteLogObserver | observer 挂 fake navigator | didPush/didPop | 条目 source=route、含路由名 | 全 |
| 自指忽略 | 同上 + 面板路由 | didPush 路由名 `cutils_log_viewer` | **不产生** route 条目（r2-#7） | 全 |
| 装配层去重 | 文件存储开启 | store 数条 → `flushForTesting()` → 装配层拉取 | 无重复条目（稳定键含 source 唯一；钩子 [log_storage.dart:451](../../../lib/log_collector/log_storage.dart) 亲验）（r2-#1 / r3-#4） | 全 |
| 桥接输出 | 注册 ViewerBridgeOutput | collect 两条（其一 suppressConsole） | Stream 收到两条、均入面板 | 全 |
| 面板过滤 | 装配层数据单测 + widget test 注入固定条目 | 切级别（**阈值 ≥**，走装配层）/ 输关键词（面板本地） | 级别过滤收窄**装配层数据集**（数据层单测）；关键词收窄**面板列表**（widget test）（r2-#15 / r3-#2） | 全 |
| 悬浮球开关 | 两种初始化 | 调 / 不调 attachViewer | 球出现 / 不出现 | Android+桌面其一实测 |

## 7 分阶段落地

1. **数据源**：`LogSource.route` + `LogCollectorHelper.network()` + `RouteLogObserver` + 单测
2. **查看器 MVP**：`ViewerBridgeOutput` + 悬浮球 + 面板（列表 / 级别配色 / 过滤 / 详情）
3. **完善 + 示范**：网络专用卡 / 堆栈折叠 / 导出按钮 + example dio 适配器与挂球演示 + README 补充（go_router / auto_route 兼容话术标「机制兼容预期，未实测」）+ 同步更新 NAVIGATION.md / PROJECT.md §七 定位描述（纯工具库 → 含日志查看器 UI，r2-#20）

每阶段收尾：`dart analyze` + `flutter test` + 相关单文件测试。

## 8 风险与回退

- **回退**：全部为新增文件（除三处纯新增修改点），回退 = 删除文件 + git revert；枚举值移除无残留。
- **面板性能**：高频日志下刷新节流 200ms 合帧；列表 `ListView.builder` 虚拟化 + 首屏仅拉时间窗内条目；上限受 `maxMemoryLogCount` 约束。
- **首屏文件 IO**（D7 全语义的代价，评审揪出）：文件存储开启时 `getAllLogs` 含磁盘流读 + 逐行 jsonDecode（[log_storage.dart:244-268](../../../lib/log_collector/log_storage.dart) 亲验；解码量不随时间窗收窄——r3-#1 核实 :307-329 先解码后过滤）；缓解 = 时间窗收窄**保留条目数**（最近 1 小时）+ 装配层去重防双卡 + 异步 loading，「全部」窗口由用户主动选择承担耗时；实测卡顿则后台 isolate 读盘 / 按日期文件粒度跳过列为存储层后续迭代项（不进本期）。
- **悬浮球误触遮挡**：可拖拽 + 松手吸边；面板打开时球隐藏。
- **navigatorKey 约束**：宿主必须给 MaterialApp/GoRouter 配 `navigatorKey`（文档写明；这是 D8 的接入代价）。
- **级别过滤语义**：`getLogs(level:)` 等值过滤已由 D7 装配层阈值过滤规避（关键词搜索在面板本地，r3-#2），不改存储 API。

## 9 待确认事项

| # | 问题 | 责任 | 是否阻塞 |
|---|---|---|---|
| 1 | ~~验收平台范围~~ 已裁（2026-10-27）：接受矩阵覆盖（D9） | 需方已裁 | 已解 |
| 2 | ~~example 网络日志演示路径~~ 已裁（2026-10-27）：A——example 新增 dio 依赖（授权），适配器为可编译可运行真代码 | 需方已裁 | 已解 |

**builder check 处置记录**（独立评审 2026-10-27，已消解项）：`isError` 三档语义矛盾 → statusCode 推导 + `level` 覆盖（D4）；D7「内存日志」表述与 `getAllLogs` 实际含文件读盘不符 → 改全语义 + 时间窗（D7、§8）；默认时间窗缺失 → 最近 1 小时；路由自指回路 → 固定路由名 + observer 默认忽略（D8）；面板清空数据破坏面 → 移除清空、面板只读；`network()` message 格式 / didRemove 覆盖 / 匿名路由显示 → 已定义。评审另确认：候选空间无更优第三路径；talker/ume 版本号为作者会话内 pub.dev 实查（评审环境无网络未能复核，出处见 §3.5）。

**第二轮独立评审处置记录**（2026-10-27，五轴全审，架构主线全部核对成立）：🔴 r2-#1 `getLogs` 内存+文件合并无去重（双卡）→ 需求方裁决**装配层合并去重**（D7 + 组件表 `log_viewer_data.dart` + §6.2 用例，`store` 双写与 `flushForTesting` 钩子均亲验）；🟡 全部采纳——r2-#2 go_router/auto_route 降级「机制兼容预期，未实测」（D5/§7）、r2-#7 自指忽略用例（§6.2）、r2-#13 attach 时序 + controller 职责面（D8）、r2-#14 network 补 tag/error/stackTrace（D4/§4）、r2-#15 阈值 ≥ 过滤（D7/§6.2）、r2-#16 恒六键（§4/§6.2）；🟢 采纳——r2-#3 行号 ：24→:25、r2-#18 barrel 口径 + 文件惯例（§5/组件表）、r2-#20 定位描述更新（§7）。评审另确认：候选空间重扫仍无更优路径；business-rules / INVARIANTS 为模板占位态，无可违反项。

**第三轮 diff 级复审处置记录**（2026-10-27，落位 9/9、新引用 4/4 精确、恒六键序列化往返保真静态核验成立）：🟡 r3-#1 D7 修订中「文件条目只补内存覆盖不到区间」在不动存储 API 约束下**无实现路径**（`getLogs` 不携带条目来源、装配层无从区分；磁盘逐行解码量不随窗口收窄）→ **撤回该表述**，正确性由稳定键去重独立保证，按日期文件粒度跳过留作存储层迭代项（D7/§8 已改）；🟢 r3-#2 过滤归属钉死（窗口/阈值在装配层、关键词在面板本地）；r3-#3 FAILED 括号取值 = `error` 截断、null 缺省 'FAILED'（§4）；r3-#4 稳定键尾补 source（D7/§6.2）。复审闭环补记：本轮 diff 复核确认 4/4 落位、撤回无残留、新引用 4/4 与源码相符；唯一消解项 = §6.2「面板过滤」行残留旧措辞「本地过滤收窄」（r3-#2 折叠漏改），按 r3-#2 既有裁决机械补齐——拆分为「级别→装配层数据单测 / 关键词→面板 widget test」，无新裁决面。
