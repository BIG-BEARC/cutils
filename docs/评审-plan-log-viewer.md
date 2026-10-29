# 评审记录：日志查看器设计方案（log-viewer）

> **被评审方案**：[docs/superpowers/specs/2026-10-27-log-viewer-design.md](superpowers/specs/2026-10-27-log-viewer-design.md)
> **评审方式**：crules-flutter 方案评审闭环——plan-reviewer 完全隔离评审（只读、不产方案），结论**不经主控复核过滤**，本文为主控机械转写**原样落盘**（含各轮全文与裁决记录）。
> **评审轮次**：R1 builder check（实现者视角）→ R2 独立全审（五轴，含需求方裁决）→ R2 修订后 diff 级复审 → R3 折叠核验闭环。2026-10-27。
> **终态**：R3 折叠核验唯一消解项（§6.2 残留措辞，按 R2 后复审既有裁决机械补齐）已落位；评审结论「无须消解」，闭环。方案已获需求方批准（2026-10-27），进入实施计划阶段。

---

## 第一轮 · builder check（实现者视角问题清单）

# 评审：log-viewer-design.md（2026-10-27 讨论稿）

> 评审纪律声明：本评审只评审、不修改被评审方案；只输出建议与发现；未调用任何修改工具。所有结论基于本次实际 Read/Grep 的代码与文档，未联网（talker/ume 版本号无法独立核实，已标注）。

## 一、builder check——实现者视角的问题清单

（按重要性排序；只列「答错会实质影响计划」项）

1. **【高】网络打点的级别映射规则自相矛盾，实现者必须猜**。`network()` 签名只有一个 `bool isError`，注释写「决定级别 error/warning vs info」——一个 bool 表达不了 error 与 warning 两档。isError=true→error、false→info？那视觉规格里网络卡 4xx=琥珀（warning 语义）对应的条目 level 是什么？调用方把 4xx 也标 isError=true 吗？那级别配色（红）与状态码配色（琥珀）在同一张卡上互相矛盾。§6.2 测试用例还要求断言「isError→level 映射正确」但全文没给映射表。**为什么改计划**：映射表决定 `network()` 签名（是否需要 `LogSeverity` 枚举参数或 `statusCode` 自动推导），这是对下游公开的 API 形状，0.5.0 定了就难改。

2. **【高】D7「按时间窗拉取内存日志」与 `getAllLogs` 实际语义不符，面板首屏性能设计与历史可见性预期都会走偏**。`LogStorage.getLogs`（lib/log_collector/log_storage.dart:244-285）在 `enableFileStorage: true` 时合并**磁盘文件**：`_getLogsFromFiles`（:291-342）遍历目录下全部 .json 逐行流式解码。而 `quickInitialize` 默认 `enableFileStorage: true`（log_collector_helper.dart:25）。后果：a) 面板首屏一次 `getAllLogs` 可能在主 isolate 做数 MB 文件 IO + jsonDecode，§8 性能风险清单完全没覆盖这一项（只写了节流和虚拟化）；b) 反过来看这有好处——面板能看到重启前的历史日志，文档没说面板要不要这个语义。**为什么改计划**：实现者需要被明确告知「首屏数据源到底是内存 only 还是内存+文件」；若要内存 only 现有 API 做不到（那「不动存储查询 API」的承诺就守不住，要加仅内存查询路径），若接受含文件则首屏要做 loading/异步分块。这直接改 MVP 的任务拆分。

3. **【中】面板默认时间窗未定义**。验收标准、数据流、§8 都依赖「时间窗」，但没给默认值（最近 1 小时？最近 N 条？）。影响 MVP 范围与 §6.2 面板测试的断言写法。

4. **【中】RouteLogObserver 与查看器自身的反馈回路未处理**。D8 面板以全屏路由 push 到宿主 navigator；若宿主在同一 navigator 挂了 `RouteLogObserver`（D5 的挂法没写清是宿主手动加 `observers:` 还是 `attachViewer` 代挂），那么**打开/关闭面板自身会产生 route 条目写进日志**。文档未说是否按路由名屏蔽自指条目。**为什么改计划**：决定 `attachViewer` 是否需要代挂 observer + 内置过滤，是 API 面与测试用例的实质差异。

5. **【中】example 的 dio 依赖矛盾**。§1 说「不引入 talker / dio 等任何第三方依赖」，§4 组件表却要求 `example/lib/network_log_dio_adapter.dart`（dio `Interceptor` 示范，宿主直接抄）——example/pubspec.yaml 现无 dio（已实读，dependencies 仅 flutter/cutils/cupertino_icons）。三选一：example 加 dio 依赖（属新增依赖，需需求方确认，且与 §1 表述冲突）、适配器降级为 README 代码片段（不落可编译文件，验收标准 3 的「网络日志」演示路径要改）、或改用 `dart:io` HttpClient 做示范。**为什么改计划**：直接决定第 3 阶段产出物形态与是否触发依赖确认流程。

6. **【低】面板「清空」按钮的语义有数据破坏面**。现成 `clearLogs()` 走 `LogStorage.clear()`（log_collector.dart:232-234 → log_storage.dart:345-367），**内存和磁盘文件一起删**。查看器面板的清空若直接调它，用户在 UI 上一点就丢了全部落盘留档——查看器按理应偏只读。文档没写清空范围，实现者可能直接复用现成 API。

7. **【低，列出不阻塞】** 小项汇总：`network()` 的 `message` 字段内容未定义（卡片主行放什么）；RouteLogObserver 未覆盖 `didRemove` 与匿名路由（settings.name == null）的显示文案；导出产物落在临时目录（log_storage.dart:388），拿到 File 后的呈现方式各平台不同（验收只到「产出文件」，够用）；首屏「先订阅 Stream 再回捞」的时序要防漏条目，属实现者职责。

## 二、真实性核对

**核对通过项**（全部实读源码确认）：

| 文档声称 | 实际 |
|---|---|
| log_entry.dart:151-156 序列化 orElse 回退 | ✅ :153-156 `LogSource.values.firstWhere(orElse: () => LogSource.custom)`（LogLevel orElse 在 :147-150，区间略宽但内容吻合） |
| log_entry.dart:43-44 `LogSource.network` 预留、无 route | ✅ 枚举全集 :30-48 为 debugPrint/console/file/exception/network/custom，无 route |
| log_entry.dart:51-102 LogEntry 十字段含 extra/threadId/suppressConsole | ✅ 全部在场；extra 为 unmodifiable Map（:101） |
| log_collector.dart:216-229 `getAllLogs(startTime/endTime/level/tag)` | ✅ 签名逐字吻合 |
| log_collector.dart:194 `addOutput` 插件点 | ✅ |
| log_collector.dart:154-191 无通知机制、仅输出器分发 | ✅ `_processLogQueue`，遍历 `_outputs` 快照分发 |
| log_collector.dart:216-249 查询/导出现成 | ✅ 含 clearLogs :232、exportLogs :237-249 |
| 内存+文件轮转+保留期 | ✅ log_storage.dart：maxMemoryLogCount :131、maxFileSize 轮转 :153/:174-217、maxFileCount 删旧 :203-211、retentionDays 清理 :406-421 |
| `getLogs(level:)` 等值过滤非范围 | ✅ :276 `entry.level != level`（文件侧 :322 同）——D7 规避理由成立 |
| log_interceptor.dart:57/:93 仅 DebugPrintInterceptor、ExceptionInterceptor 两个具体类 | ✅ grep 全文件：abstract :14 + 两个具体类，无第三者 |
| FileLogOutput/NetworkLogOutput 占位类维持现状 | ✅ log_output.dart:89/:125，构造即抛 UnimplementedError（:104/:140） |
| `FileLogInterceptor` 实际不存在、README 不符 | ✅ grep 全 lib 无此类定义；README.md:26 架构图确有其名 |
| D6 suppressConsole 语义推演 | ✅ 与代码一致：条目照常入库（log_collector.dart:176-178 仅跳 `output.isConsole`），`LogOutput.isConsole` 默认 false（log_output.dart:28）——ViewerBridgeOutput 不 override 即收全量条目，推演成立 |
| helper 无 network()、quickInitialize/按级别方法现状 | ✅ log_collector_helper.dart 全文核实 |
| log_collector_export.dart 导出面扩大为纯新增 | ✅ 现导出 7 文件（:16-31） |
| 升 0.5.0 | ✅ pubspec.yaml:3 `version: 0.4.0` |
| 四平台纯 Flutter 可行性背景 | ✅ lib/ 已有 5 处 material import 先例（lib/ui/calculate_utils.dart:1 等），viewer 引 widgets 不破项目形态 |

**不符项 / 无法核实项**：

1. ❌ **D7「按时间窗拉取内存日志」**——实际 `getAllLogs` 在文件存储开启（默认开）时合并磁盘文件全量流读（log_storage.dart:253-266、:291-342），不是只读内存。该表述已进 D7 决策与数据流图，须修正（见 builder check #2）。
2. ⚠️ **「talker 5.2.0 / ume 2.0.9（pub.dev 实查）」**——本评审无网络工具，无法核实版本号与特性描述（无悬浮入口、仅 Android/iOS 等）。§3.5 对标表的可信度依赖作者当时实查，评审面不背书。

## 三、更优替代扫描

不预设自建最优，独立枚举候选路径：

- **引入 talker_flutter（文档候选 B）**：否决理由成立——双日志系统、history 与文件留档撕裂、下游被动背依赖；与我对该库公开形态的了解一致（版本号未能独立核实）。
- **本仓数据喂 talker UI（候选 C）**：否决成立——依赖只为显示、双向同步接缝长期维护成本高。
- **ume（候选 D）**：否决成立——debug 工具定位、桌面不可用（其 VM Service 机制与需求「生产可用悬浮球」不符）。
- **DevTools / VM Service 看日志**：零开发量但不满足「App 内随时唤出、真机/生产可用」需求面，排除。
- **无悬浮球、仅调试构建入口（菜单/手势 push 面板）**：比悬浮球省掉 Overlay 拖拽/吸边/吸边动画一整套，是唯一值得列出的**更简裁剪项**——但需求已定「悬浮球随时唤出」，此为需求面变更非技术更优，仅作记录供需求方知情；不构成对方案的推翻。
- **面板纯 Stream 消费、不回捞**：更简但丢重启前历史，文档「首屏回捞 + Stream 增量」混合更强，选择正确。
- **Timer 轮询 getAllLogs 替代 ViewerBridgeOutput**：少写一个类，但文件存储开启时每轮全量读盘且不实时，文档的 Output 插件点方案更强。
- **go_router 专属 observer 替代 NavigatorObserver**：文档反向选择更普适的 NavigatorObserver（D5），正确。
- **viewer 拆独立 package**：违背零依赖与单仓现状，排除。

**结论**：未发现比文档更简单且不砍需求、或更强且更省的整体路径；「LogOutput 插件点桥接 + NavigatorObserver + UI 层本地过滤」三个核心选型在候选空间内各自占优。文档候选对比表没有漏掉有竞争力的第三路径。

## 整体结论

技术通过方向成立，但有 2 个 🔴 须消解后才宜排实现计划：
- 🔴 #1 网络打点 `isError` 单 bool 与「error/warning vs info」三档语义矛盾，公开 API 形状未定；
- 🔴 #2 D7「内存日志」表述与 `getAllLogs` 实际含文件读盘的语义不符，面板首屏性能设计与数据源决策建立在此之上。

另有 🟡 三项（默认时间窗、RouteLogObserver 自指回路、example dio 依赖矛盾）建议随修订一并写清。无范围夹带——「老行为变更清单」三项经核均为纯新增，与代码现状一致。

### 第一轮处置记录（转写自方案文档 §9）

**builder check 处置记录**（独立评审 2026-10-27，已消解项）：`isError` 三档语义矛盾 → statusCode 推导 + `level` 覆盖（D4）；D7「内存日志」表述与 `getAllLogs` 实际含文件读盘不符 → 改全语义 + 时间窗（D7、§8）；默认时间窗缺失 → 最近 1 小时；路由自指回路 → 固定路由名 + observer 默认忽略（D8）；面板清空数据破坏面 → 移除清空、面板只读；`network()` message 格式 / didRemove 覆盖 / 匿名路由显示 → 已定义。评审另确认：候选空间无更优第三路径；talker/ume 版本号为作者会话内 pub.dev 实查（评审环境无网络未能复核，出处见 §3.5）。

---

## 第二轮 · 独立全审（五轴）

# 评审文档：docs/superpowers/specs/2026-10-27-log-viewer-design.md

> 评审纪律声明：本评审为独立第三方只读评审——只评审、不修改被评审方案与代码，只输出发现与建议；与方案产出过程完全隔离。全部证据出自本会话实际 Read/Grep 结果（file:line 随条附注）；读不到的明说。

## 轴一 真实性核对（验边不验节点）

**核对通过项**（逐个打开被引文件验证，均属实）：
- `getAllLogs(startTime/endTime/level/tag)` 存在且签名一致（lib/log_collector/log_collector.dart:216-229，引用精确）；`addOutput` 插件点（log_collector.dart:194，精确）；输出分发仅经 `_processLogQueue` 的 output 循环（log_collector.dart:154-191，无其他通知机制，「仅输出器分发」属实）。
- D6 关系断言成立：分发层仅 `if (entry.suppressConsole && output.isConsole) continue;`（log_collector.dart:178）——`ViewerBridgeOutput` 保持 `isConsole=false` 即可收到 suppressed 条目，与 log_output.dart:22-28 声明制契约相符。
- `DebugPrintInterceptor` :57 / `ExceptionInterceptor` :93（log_interceptor.dart，行号精确）；`LogSource.network` 预留且无打点方法（log_entry.dart:43-44 + log_collector_helper.dart 仅 log/debug/info/warning/error/fatal）；无 `route` 枚举值、无 observer（lib/log_collector/ 下 Glob 仅 8 文件）。
- `LogEntry` 十字段齐备（log_entry.dart:51-102）；序列化 orElse 回退真实存在（log_entry.dart:147-150 level→info、153-156 source→custom——引用范围 151-156 覆盖后者）。
- `enableFileStorage` 默认 true 属实但**行号差一**：实际 lib/log_collector/log_collector_helper.dart:25，:24 是 `minLevel`（见发现 3）。
- `clear()` 连文件一起删属实（log_storage.dart:344-367，:345 为函数体首行）；`maxMemoryLogCount` 上限属实（log_collector_config.dart:70、log_storage.dart:131）；`getLogs` 合并磁盘流读属实（log_storage.dart:244-285，逐行 decode 在 :291-342 经 :259 调入）。
- 范围外说明属实：`FileLogInterceptor` 仅存在于 lib/log_collector/README.md:26 的架构图，lib 无此类（Grep 全仓仅 docs+README 命中）；`FileLogOutput`/`NetworkLogOutput` 占位类抛 `UnimplementedError`（log_output.dart:104、140）。
- 消费侧反查（D7 前提的用 X 实现验证）：getAllLogs 的既有测试断言**全部关闭文件存储**后才断言条数（test/log_collector/log_collector_suppress_console_test.dart:100-107、122-129 等）——即内存+文件并存路径无测试覆盖，直接引出发现 1。

发现：

| # | 发现 | 级别 | 证据 | 建议 |
|---|---|---|---|---|
| 1 | **`getLogs` 内存+文件合并无去重**：同一条日志本会话既写内存又写文件（log_storage.dart:114-124 store 双写；文件 sink 默认 5s 周期 flush，config:76），flush 后磁盘副本可读，`getLogs` 把两份都 addAll（log_storage.dart:250-266，无任何去重）。D7 面板首屏直取 `getAllLogs` 全语义 → 默认「最近 1 小时」窗口内，运行一分钟后即每条日志出现两张卡。这是 D7「现场排查核心价值」正面撞上的自身行为面，文档全文未提 | 🔴 | log_storage.dart:250-266、:114-124、:76；文档 D7/§6.2/§8 无去重表述 | 在 D7 明确去重责任层（建议面板/桥接层按 timestamp+level+tag+message 稳定键去重，或「文件仅补内存窗口外/重启前」合并策略，见轴三-11），并在 §6.2 补用例：文件存储开启 + `flushForTesting()` 后断言 getAllLogs/面板无重复。存储 API 是否动由需求方裁决 |
| 2 | D5/D8「go_router（observers:/navigatorKey 均支持）、auto_route 通吃」为仓库内不可核断言：cutils 与 example 均无这两个依赖（example/pubspec.yaml Grep `go_router\|auto_route\|dio` 前两者零命中），评审环境无网络不能核 pub.dev；文档自标「大概率不动」属诚实对冲 | ❓🟡 | example/pubspec.yaml（仅 dio 相关注释行命中，无依赖）；lib/pubspec.yaml 同 | 依据强度降级表述：机制层（Flutter 通用 NavigatorObserver）成立，版本层未核；验收只实测 example 实际接入的路由形态，README 对 go_router/auto_route 的话术标注「机制兼容预期，未实测」 |
| 3 | 引用行号 off-by-one：D7 引 `enableFileStorage` 为 log_collector_helper.dart:24，实际 :25（:24 为 minLevel 默认值） | 🟢 | log_collector_helper.dart:23-26 | 修订顺带改 :25 |
| 4 | D8 OverlayEntry 挂载机制与 Flutter 通用机制相符：`navigatorKey.currentState.overlay` 取根 Overlay、`OverlayEntry.insert` 置顶；后 push 的路由 entry 插于既有 entry 之下，球浮于面板之上，与 §8「面板打开时球隐藏」自洽。属机制层判断（本环境无法运行验证） | 🟢 | 文档 D8/§8；Flutter 框架通用行为 | 无需改；注意发现 13 的时序缺口 |
| 5 | §3.5 talker 5.2.0 / ume 2.0.9 版本号：文档 §9 已自述「评审环境无网络未能复核」；本次评审同样无网络，维持「未复核」分级，不构成阻塞 | 🟢 | 文档 §9 处置记录 | 维持现处理即可 |

## 轴二 内部一致性

| # | 发现 | 级别 | 证据 | 建议 |
|---|---|---|---|---|
| 6 | 交叉核对通过：statusCode→level 推导三处一致（D4「null/5xx→error、4xx→warning、其余→info」= §4 契约注释 = §6.2）；时间窗「最近 1 小时」两处一致（D7、§8）；面板路由名 `cutils_log_viewer` 两处一致（D8、组件表 route_log_observer 行）；extra 六键 §4 与 §6.2 一致；§9 builder-check 处置记录与正文改写一一对应，未发现修订残留（前后版本语句并存） | 🟢 | 文档 D4/§4/§6.2/D7/§8/D8/§9 | 无 |
| 7 | D8 设计进的自指回路防护（observer 默认忽略 `cutils_log_viewer`）在 §6.2 无用例：RouteLogObserver 用例仅测 didPush/didPop（§6.2 第 2 行），防回路行为无回归拦截 | 🟡 | 文档 D8 vs §6.2 | §6.2 补一行：面板路由 didPush → 断言不产生 route 条目 |

## 轴三 更优替代候选空间重扫（独立枚举，不预设）

| # | 候选 | 判断 |
|---|---|---|
| 8 | 文档已列四候选复核：B 引 talker_flutter（双系统/history 撕裂/下游背依赖）、C 本仓数据喂 talker UI（依赖只为显示、接缝维护）、D ume（移动端+debug 定位）——否决理由均与代码/生态事实相符；A 自建采纳理由（数据层现成、零新依赖）经轴一核实成立 | 🟢 成立 |
| 9 | 文档未列候选逐一排除：DevTools/VM Service 形态（同 ume 之败，桌面/生产不可用）；无 UI 仅 exportLogs+分享（砍掉「随时查看」核心需求）；球+BottomSheet 替全屏路由（形态变体非路径差异）；核心加 ChangeNotifier 通知（违背 D6 零核心改动，addOutput 插件点已够）；复用 lib/event 事件总线广播条目（把 event_bus 依赖耦进 log_collector，专用 Stream 更干净） | 🟢 均不优于现方案 |
| 10 | 结论：**未发现比文档更简（不砍需求）或更强（更省）的实现路径**；架构主线（插件点复用 + Overlay 挂载 + 零核心改动）为当前约束下的合理最优 | 🟢 |
| 11 | 值得列出的补强候选（非替代路径）：面板首屏改「内存全量 + 文件仅补重启前/内存窗口外」合并策略，可同时消解发现 1 的重复并缩短首屏读盘——但偏离 D7「全语义直取」的简单性，是否采纳归需求方权衡，仅记录 | 🟢 供参考 |

## 轴四 可实现性风险（builder 视角，按实现顺序）

| # | 发现 | 级别 | 证据 | 建议 |
|---|---|---|---|---|
| 12 | 发现 1 的实施面后果：实现者在 example 验收 #3 数分钟内即撞见重复卡片，届时 D7 未定义去重责任层，只能临场发明并写进实现，与文档脱节 | 🔴 | 同发现 1 | 随发现 1 一并在方案层消解后再开工 |
| 13 | `attachViewer` 生命周期未定义：MaterialApp 首帧前 `navigatorKey.currentState` 为 null——attach 时是抛错、静默还是延迟重试？且 `LogViewerController` 无职责定义（组件表仅一行「LogViewerController」），缺 detach/运行期移除球的 API（release 关闭悬浮球场景无口子） | 🟡 | 文档 D2/D8/§4 组件表 | D8 补：attach 时序约定（建议内部监听首帧或文档要求 runApp 后调用）+ controller 最小职责面（attach/detach/显隐） |
| 14 | `network()` 契约缺口：无 `tag` 参数（条目 tag 取值未定义；helper 现有各方法各有默认 tag 惯例——log_collector_helper.dart:64/81/91/100）；无 `error`/`stackTrace` 参数——FAILED 场景的异常对象无处安放（`LogEntry.error` 字段现成，log_entry.dart:71），只能塞进 responseSummary 字符串 | 🟡 | 文档 §4 契约 vs log_collector_helper.dart / log_entry.dart | network() 补可选 `tag`（默认 'network'）与 `error`/`stackTrace` 透传 |
| 15 | 面板级别过滤语义未定义：精确等于还是阈值 ≥（行业惯例）？D7 只说「本地过滤规避 getLogs 等值局限」（存储等值过滤属实：log_storage.dart:276、322），面板自身语义没写死，§6.2「切级别」断言写不死 | 🟡 | 文档 D7/§6.2 | 写明阈值语义（建议 ≥ 所选级别） |
| 16 | extra 六键中 `statusCode=null` 时「键存在值为 null」还是「键缺省」未定（§6.2「extra 六键齐」暗示恒存在）；序列化往返行为（LogEntry.toJson 直接放 extra map，null 值键可存活）应写明，防 builder 自选 | 🟡 | 文档 §4/§6.2；log_entry.dart:139 | 契约注释补一句：恒六键，无值即 null |
| 17 | example 验证可行性：本机 darwin，D9「Windows/macOS 本机其一」macOS 侧可落地；lib 已有 5 处 `flutter/material.dart` import 先例（lib/ui/image_utils.dart:1、lib/ext/widget_ext.dart:1 等），view/ 目录不破坏依赖姿态；example 现无 dio（Grep 核实），新增 dio 与 §9-2 授权一致 | 🟢 | Grep 结果随条 | 无 |
| 18 | 导出面比 §1 表述多一层：新增 viewer 系列经 log_collector_export.dart 后，自动经顶层 barrel（lib/cutils.dart:47 已 re-export log_collector_export）进入 `package:cutils/cutils.dart` 公开表面；且 `view/` 子目录为本仓新形态（其余模块扁平或领域目录）。§1 表只写「log_collector_export.dart 导出面扩大」 | 🟢 | lib/cutils.dart:47 | CHANGELOG 按顶层 barrel 口径写导出面扩大；新文件沿用宪法 §十六 import 分组头 + 作者块惯例（方案未提，提醒） |

## 轴五 记忆库对照

| # | 发现 | 级别 | 证据 | 建议 |
|---|---|---|---|---|
| 19 | business-rules.md 与 INVARIANTS.md 均为**模板态**：前者仅 WR-WEIGH-001~003 格式示例（占位声明见 :46），后者仅 INV-CONN-001 示例占位（:53）——无本项目实际业务规则/不变量，无可违反项，实质对照跳过并如实说明 | 🟢 | .claude/memory/business-rules.md:38-67、INVARIANTS.md:45-58 | 无 |
| 20 | 定位软张力（非不变量违反）：NAVIGATION.md:3 自述「cutils 是纯工具库（无业务页面/路由/状态管理）」、PROJECT.md §七「类型 B 纯 Dart 工具模块」——方案在 lib 内引入 widget+全屏路由 UI 是该自述的新例外。需求本身要求 App 内悬浮球，属合理演进，但方案未安排同步更新定位描述 | 🟢 | NAVIGATION.md:3；PROJECT.md §七 | 落地阶段一行更新 NAVIGATION/PROJECT 定位描述，防后续会话按「无 UI」旧定位误判 |

## 检查设计说明（负证据交代）

本轮刻意设计了三类「预期可能失败」的检查，其中两类的失败预期被命中：(1) 对 D7「getAllLogs 全语义」做消费侧反查 + 去重证伪（读 store 双写与 getLogs 合并路径找去重）——预期经不起追问，命中，产出发现 1/12；(2) 全部 file:line 引用逐个对表——预期长文档存在引用漂移，命中一处（发现 3）；(3) 对 §6.2 用例表反推「已设计行为中哪些无用例」——命中发现 7（自指忽略无用例）。其余核对通过项已列于轴一「核对通过清单」，非未检查。

## 整体结论

**有 🔴 须消解**：发现 1（getLogs 内存+文件合并无去重，直接冲击 D7 面板数据源、§6.2 用例设计与 example 验收）须在方案层补去重决策与用例后方可实施；另 🟡 六条（2、7、13、14、15、16）建议随修订一并处理。架构主线（管线插件点复用、Overlay 挂载、零核心改动、候选否决理由）经逐条核对成立，消解该条后方案可行。

### 第二轮裁决记录（需求方 2026-10-27，AskUserQuestion）

- **r2-#1（🔴 getLogs 内存+文件合并无去重）**：需求方裁决「**装配层合并去重**（推荐项）」——去重责任落 viewer 侧数据装配层，不动存储查询 API。
- **其余九条（r2-#2/#7/#13/#14/#15/#16 🟡 + r2-#3/#18/#20 🟢）**：需求方裁决「**全部采纳**」。

**第二轮独立评审处置记录**（转写自方案文档 §9）：🔴 r2-#1 `getLogs` 内存+文件合并无去重（双卡）→ 需求方裁决**装配层合并去重**（D7 + 组件表 `log_viewer_data.dart` + §6.2 用例，`store` 双写与 `flushForTesting` 钩子均亲验）；🟡 全部采纳——r2-#2 go_router/auto_route 降级「机制兼容预期，未实测」（D5/§7）、r2-#7 自指忽略用例（§6.2）、r2-#13 attach 时序 + controller 职责面（D8）、r2-#14 network 补 tag/error/stackTrace（D4/§4）、r2-#15 阈值 ≥ 过滤（D7/§6.2）、r2-#16 恒六键（§4/§6.2）；🟢 采纳——r2-#3 行号 ：24→:25、r2-#18 barrel 口径 + 文件惯例（§5/组件表）、r2-#20 定位描述更新（§7）。评审另确认：候选空间重扫仍无更优路径；business-rules / INVARIANTS 为模板占位态，无可违反项。

---

## 第二轮修订后 · diff 级复审（R3 输入）

# diff 级复审报告：2026-10-27-log-viewer-design.md（第二轮修订后）

评审纪律：只评审、不修改；只输出发现。全部结论以下列实际读取的文件为据（本轮实读：docs/superpowers/specs/2026-10-27-log-viewer-design.md 全文、lib/log_collector/log_collector_helper.dart、lib/log_collector/log_storage.dart、lib/log_collector/log_entry.dart、lib/cutils.dart、lib/log_collector/log_collector.dart 局部；本角色无 Bash，未运行代码，序列化往返为静态核验并已注明）。

## 一、落位完整性（9 项修订）：9/9 真实落位、与描述一致，nothing to flag

1. D7 重写——:34 四要素齐：稳定键 timestamp+level+tag+message、文件只补内存覆盖不到区间、时间窗最近 1 小时、阈值 ≥；行号已改 helper:25；标 r2-#1。
2. D4/§4——:31 tag 默认 'network' + error/stackTrace 透传（r2-#14）；:100-102 签名；:104-105 恒六键（r2-#16）。
3. D5 降级——:32「机制兼容预期——未实测」；§7:176 README 同口径。
4. D8——:35 attach 时序（runApp 后、首帧前 currentState null、延迟处理不抛错不丢球，r2-#13）+ Controller 四职责 attach/detach/showBall/hideBall。
5. 组件表——:77 log_viewer_data.dart 装配层行 + :87 新文件惯例注（r2-#18）。
6. §6.2——:164 network 全参断言、:166 自指忽略、:167 装配层去重（flushForTesting + :451）、:169 阈值 ≥。
7. §5 barrel 口径——:143 cutils.dart:47 亲验标注。
8. §7/§8——:176 定位描述更新（r2-#20）；:184 缓解面对齐装配层。
9. §9——:198 第二轮处置记录完整，与正文实际改动逐条对应。

## 二、新引入引用真实性：4/4 精确，nothing to flag

- log_collector_helper.dart:25 = `bool enableFileStorage = true,` ✅
- log_storage.dart:113-124 = store()：内存写 :116-118 + 文件写 :121-123，「双写」属实 ✅
- log_storage.dart:451 = `Future<void> flushForTesting() async {`（:450 @visibleForTesting），语义正是装配层去重用例所需钩子 ✅
- cutils.dart:47 = `export 'log_collector/log_collector_export.dart';`，该导出文件存在 ✅
- 波及面顺核：getLogs 合并无去重 :244-268 属实（:250-266 两路 addAll）；log_storage.dart:345 为 clear() 声明，上层 LogCollector.clearLogs() 在 log_collector.dart:232 真实存在，组件表引用无误。

## 三、一致性回归

关键核验结论：「恒六键 + 往返保真」表述成立（静态核验）。toJson 将 extra 原样写入不滤键（log_entry.dart:139）→ jsonEncode 落盘（log_storage.dart:160，dart:convert 对 Map 内 null 值序列化为 JSON null、键保留）→ jsonDecode 读回（:312）→ fromJson 走 `json['extra'] != null` 分支以 Map.from 整表复制（log_entry.dart:162-166），null 值键存活。注：无执行能力，此为标准库语义 + 全链路源码静态核验，非运行结果。

发现 4 条：

| # | 发现 | 严重度 | 证据 | 建议 |
|---|---|---|---|---|
| 1 | D7 ②「文件条目只补内存覆盖不到的区间」在「不动存储查询 API」约束下无可行实现路径，且「首屏读盘量随之收窄」（:34）与 §8「进一步收窄读盘量」（:184）与实现不符 | 🟡 | (a) 装配层唯一数据源 getAllLogs（log_collector.dart:216-229 → _storage.getLogs）返回内存+文件合并列表、不携带存储来源，装配层无法得知内存覆盖下界、无法区分文件条目；无内存-only 查询。(b) 即便退化为 getLogs(startTime: 下界)，log_storage.dart:307-329 对每行先 jsonDecode+fromJson（:312-313）再时间窗短路（:316）——磁盘流读与解码量不随窗口/区间收窄，收窄的只是保留条目数。② 对正确性也冗余（①稳定键去重已防双卡） | 三选一：删 ②（①+③ 已保证正确性与结果集有界）；或改述为「保留条目收窄」而非「读盘量收窄」；或解冻最小存储能力（按日期文件粒度跳过窗外文件）并同步更新「不动存储 API」表述与 §8 口径 |
| 2 | D7 标题「过滤在 UI 层做」vs 正文 ③④ 归装配层（:34）vs 组件表 log_viewer_data.dart「时间窗/阈值过滤」（:77）vs §6.2 用例名「面板过滤」（:169）措辞不统一 | 🟢 | 语义可调和（同在 view/、共同点是「不动存储 API」），但实施者可能把阈值过滤落面板 widget 致双重过滤 | 一句话钉死归属：窗口/阈值过滤在装配层执行，关键词搜索在面板本地执行 |
| 3 | §4 message 格式「FAILED (timeout)」（:106）括号文案来源未定义；本轮新增 error 参数（:101）后未说明是否即其来源 | 🟢 | :106 属第一轮内容，但本轮契约新增 error/stackTrace 后衔接未交代 | §4 补一句 FAILED 括号取值来源（建议 error.toString() 截断 + error 为 null 时缺省文案） |
| 4 | 稳定键不含 source，同微秒同内容跨来源条目会被过合并 | 🟢 | :34 稳定键定义；source（log_entry.dart:62）不参与键；触发需同微秒+四字段全同，概率极低，系已裁决方案固有代价 | 可不改；要收口则键尾补 source，成本近零 |

其余回归面无新矛盾：D4 tag 默认值三处一致（'network'）；D5 口径两处逐字一致；D7/组件表/§8 语义同一套（除 #1）；D8 Controller 职责两处一致；§9 记录与正文逐条对得上；「纯新增 API」声明与三处修改点自洽，LogSource 加值有 orElse 回退（log_entry.dart:153-156）佐证兼容说法。

**整体结论**：无 🔴；有 🟡 1 项（D7 ② 实现路径与「收窄读盘量」表述，发现 #1）建议消解后定稿——不影响装配层合并去重 + 时间窗的架构主线成立。

关键文件：
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/docs/superpowers/specs/2026-10-27-log-viewer-design.md
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/lib/log_collector/log_storage.dart
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/lib/log_collector/log_collector.dart
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/lib/log_collector/log_entry.dart
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/lib/log_collector/log_collector_helper.dart
- /Users/chuxiong/AndroidStudioProjects/flutter/cutils/lib/cutils.dart

### 第三轮处置记录（转写自方案文档 §9）

**第三轮 diff 级复审处置记录**（2026-10-27）：🟡 r3-#1 D7 修订中「文件条目只补内存覆盖不到区间」在不动存储 API 约束下**无实现路径** → **撤回该表述**，正确性由稳定键去重独立保证，按日期文件粒度跳过留作存储层迭代项（D7/§8 已改）；🟢 r3-#2 过滤归属钉死（窗口/阈值在装配层、关键词在面板本地）；r3-#3 FAILED 括号取值 = `error` 截断、null 缺省 'FAILED'（§4）；r3-#4 稳定键尾补 source（D7/§6.2）。四条均属既有裁决的落位修正与措辞收口，无新裁决面，未再请裁决。

---

## 第三轮 · 折叠核验（闭环复审）

# 评审-plan-日志查看器 · 第三轮复审（折叠核验）

> 评审纪律：本角色只评审、不修改被评审方案；只输出发现与建议；未调用任何修改工具。本轮为 diff 级复审，仅核任务单给定核对面，不做全量重审。
> 被评审文档：/Users/chuxiong/AndroidStudioProjects/flutter/cutils/docs/superpowers/specs/2026-10-27-log-viewer-design.md

## 一、r3 四条折叠落位核对

| # | 条目 | 落位结论 | 证据 |
|---|---|---|---|
| 1 | r3-#1 撤回（🟡） | ✅ | D7（文档 :34）明写「原修订『文件条目只补内存覆盖不到区间』r3-#1 撤回——装配层无从区分条目来源，该优化在不动存储 API 约束下无实现路径，按日期文件粒度跳过留作存储层后续迭代项」；§8 首屏文件 IO（:185）缓解口径已改为「时间窗收窄保留条目数」，且「按日期文件粒度跳过列为存储层后续迭代项（不进本期）」。撤回理由经源码证实：getLogs 返回 Future<List<LogEntry>>（log_storage.dart:244），内存 addAll（:254）与文件 addAll（:265）合并进同一列表，LogEntry 无存储来源标记字段——装配层确无从区分 |
| 2 | r3-#2 过滤归属（🟢） | ✅ | D7 标题（:34）「窗口/阈值过滤在装配层、关键词搜索在面板本地」；§8 级别过滤语义条（:188）「已由 D7 装配层阈值过滤规避（关键词搜索在面板本地，r3-#2）」 |
| 3 | r3-#3 FAILED 括号（🟢） | ✅ | §4 契约注释（:106-107）「无状态码："POST /api/y -> FAILED (<error 截断>)"，error 为 null 时括号缺省 'FAILED'（r3-#3）」，与处置口径（null 时输出 `-> FAILED`）一致；§9 处置记录同口径 |
| 4 | r3-#4 稳定键含 source（🟢） | ✅ | D7（:34）「稳定键去重（timestamp+level+tag+message+**source**，r3-#4）」；§6.2 装配层去重行（:168）「稳定键含 source 唯一……（r2-#1 / r3-#4）」 |

## 二、撤回残留检索

✅ 无残留。全文检索「只补内存 / 覆盖不到 / （读盘量）随之收窄」仅命中 :34（撤回声明引述）与 :201（§9 处置记录引述）——均为记录撤回事实的合法引文，非残存主张。§8 现表述为「解码量不随时间窗收窄」，方向正确。

## 三、新引用精确性核对（逐个到源码）

| 引用 | 结论 | 证据 |
|---|---|---|
| lib/log_collector/log_storage.dart:244-268「getLogs 合并无去重」 | ✅ 精确 | :244 签名；:253-255 内存 addAll、:258-266 文件 addAll，全程无去重；:268 起才是 where 过滤 |
| lib/log_collector/log_storage.dart:307-329「先逐行解码后过滤」 | ✅ 精确，断言成立 | :307 逐行流、:312 jsonDecode(line)、:313 fromJson，:316-327 时间窗/级别/tag 过滤在解码之后——窗口外的行同样被解码，「解码量不随时间窗收窄」成立 |
| lib/log_collector/log_collector_helper.dart:25「enableFileStorage 默认 true」 | ✅ 精确 | :25 `bool enableFileStorage = true` |
| lib/log_collector/log_storage.dart:113-124「store 双写」 | ✅ 精确 | :114 签名，:116-118 内存、:121-123 文件 |

顺带核验仍存活引用 log_storage.dart:451（flushForTesting，:449-453，:451 签名行）——精确，未失效。

## 四、新发现

| # | 发现 | 严重程度 | 原因 / 证据 | 建议（只建议，不改） |
|---|---|---|---|---|
| 1 | §6.2「面板过滤」用例与 r3-#2 钉死的过滤归属矛盾 | 🟡 | 文档 :170：「切级别（阈值 ≥）/ 输关键词 → 列表按本地过滤收窄（r2-#15）」——把切级别也归入「本地过滤」。而 D7 标题与 §8（r3-#2 落点）钉死「窗口/阈值过滤在装配层、关键词搜索在面板本地」，组件表 log_viewer_data.dart 行（:77）亦将阈值过滤列在装配层。r3-#2 处置时落点未覆盖 §6.2 该行，残留旧措辞；照此行实施会把阈值过滤写成面板本地逻辑 + widget test，与装配层分层设计冲突 | 拆分该用例：切级别 → 装配层阈值过滤（数据层单测覆盖）；输关键词 → 面板本地过滤（widget test）；「本地过滤收窄」措辞只保留给关键词搜索 |

其余核对面内未发现新缺陷：编号无断裂（r3-#1~#4 连续，§9 处置记录与正文落位一一对应）；r3-#3 的「括号缺省 'FAILED'」措辞结合上下文无歧义；组件表 panel 行「工具栏（搜索/级别过滤/时间窗/导出）」属 UI 入口语义，与装配层执行不构成硬矛盾。另注：任务单所写「§3 决策表 D7 条」在文档中实际位于「## 2 核心决策」——为任务单侧章节编号笔误，落位内容本身正确，不计缺陷。

## 五、整体结论

折叠 4 条全部正确落位、撤回无残留、4 处新引用全部与源码相符；仅存 1 处 🟡 交叉措辞矛盾（§6.2 :170）。

**仍有消解项：#1（§6.2「面板过滤」用例「本地过滤收窄」措辞与 D7/§8 装配层阈值过滤归属矛盾，须拆分或改写）**

### 闭环补记（转写自方案文档 §9）

复审闭环补记：本轮 diff 复核确认 4/4 落位、撤回无残留、新引用 4/4 与源码相符；唯一消解项 = §6.2「面板过滤」行残留旧措辞「本地过滤收窄」（r3-#2 折叠漏改），按 r3-#2 既有裁决机械补齐——拆分为「级别→装配层数据单测 / 关键词→面板 widget test」，无新裁决面。补齐后机械自检：全文过滤归属表述一致（D7/组件表/测试行/风险条），「本地过滤收窄」仅存于处置记录引文。**评审至此无须消解项，闭环。**
