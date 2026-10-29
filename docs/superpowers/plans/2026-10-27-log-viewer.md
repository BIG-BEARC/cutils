# 日志查看器（悬浮球 + 面板）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 cutils 增加纯 Flutter 日志查看器——Overlay 悬浮球（默认关）唤出全屏面板，数据接现有 log_collector 管线（控制台/异常/网络打点/路由四类日志，级别配色对标 talker 规格表）。

**Architecture:** 零核心改动：网络打点走 `LogCollectorHelper.network()` 统一入口（HTTP 库解耦，dio 适配器放 example）、路由走原生 `NavigatorObserver`、实时刷新走 `addOutput` 插件点桥接 Stream；面板数据由装配层统一 `getAllLogs` + 稳定键去重 + 窗口/阈值过滤（D7）。

**Tech Stack:** Flutter（material，四平台无分支）、`dart:async` Stream；本体零新增第三方依赖（example 示范加 dio，已授权）；测试 `flutter_test` + `mocktail`。

**Spec:** `docs/superpowers/specs/2026-10-27-log-viewer-design.md`（已批准，评审三轮闭环；本计划从该文档论证，执行者两份都要读）

## Global Constraints

- **cutils 本体零新增第三方依赖**；仅 example 可加 dio（2026-10-27 需求方授权）。
- **不动存储层**：`lib/log_collector/log_storage.dart` 零修改；不新增存储查询 API。
- **面板只读**：不暴露 `clearLogs()`（连落盘留档一起删，数据破坏面）；导出走现成 `exportLogs()`。
- **面板路由名固定** `cutils_log_viewer`（常量 `RouteLogObserver.panelRouteName`），observer 默认忽略之。
- **extra 恒六键**：`method / url / statusCode / durationMs / requestSummary / responseSummary`——无值即 null，键不缺省。
- **视觉规格（spec §4）**：verbose `#9E9E9E` / debug `#64B5F6` / info `#81C784` / warning `#FFB74D` / error `#E57373` / fatal `#D32F2F`；面板底色 `#1E1E1E`。
- **新文件惯例**（宪法 §十六）：`// Dart imports:` → `// Flutter imports:` → `// Project imports:` 分组头注释 + `/// * @Author: chuxiong` 作者文档块；业务注释中文。
- **验证硬门**：`dart analyze` 零 warning；`flutter test` 全绿。
- **提交降级**（宪法 §二 覆写 superpowers）：各任务的 Commit 步骤**不自动执行**，任务收尾改为提示「本任务完成，变更留待审阅」；仅当需求方发出 `commit` 指令时按宪法流程暂存提交。
- 阶段任务全部完成后升 `pubspec.yaml` 版本 0.5.0 + CHANGELOG（按顶层 barrel 口径写导出面扩大——viewer 系列经 `log_collector_export.dart` 自动进入 `package:cutils/cutils.dart`，[lib/cutils.dart:47](../../../lib/cutils.dart)）。

## Review Focus

评审揪出、单测必须钉死的失败面（每条已落进归属任务）：

1. **文件存储开启时双写双卡**（store 内存+文件双写，getLogs 合并无去重）→ Task 4 用 `flushForTesting()` 后断言无重复。
2. **extra 恒六键经文件序列化往返**（toJson 不滤 null 键、fromJson 整表复制）→ Task 1 round-trip 断言六键存活。
3. **suppressConsole 条目仍进面板**（ViewerBridgeOutput 不得 override `isConsole`）→ Task 3 断言两条都到 Stream。
4. **查看器自指回路**（observer 记录面板自身的 push/pop）→ Task 2 断言面板路由不产生条目。
5. **首帧前调用 attachViewer**（`navigatorKey.currentState` 为 null）→ Task 7 时序测试：不抛错、帧后球出现。

---

### Task 1: `LogCollectorHelper.network()` 网络打点契约

**Files:**
- Modify: `lib/log_collector/log_collector_helper.dart`（类尾追加方法）
- Test: `test/log_collector/log_collector_network_test.dart`

**Interfaces:**
- Consumes: 既有 `LogCollectorHelper.instance.collect` / `LogEntry` 构造（全部现成）。
- Produces: `static Future<void> LogCollectorHelper.network({required String method, required String url, int? statusCode, int? durationMs, String? requestSummary, String? responseSummary, LogLevel? level, String tag = 'network', Object? error, StackTrace? stackTrace})`。条目固定 `source: LogSource.network`、`suppressConsole: false`。

- [ ] **Step 1: 写失败测试**

沿 `test/log_collector/log_collector_suppress_console_test.dart` 的骨架（`TestWidgetsFlutterBinding.ensureInitialized()`、`setUp/tearDown` 调 `logCollector.dispose()`、`_pumpUntil` 排空队列）。初始化用 `LogCollectorHelper.quickInitialize(minLevel: LogLevel.verbose, enableFileStorage: false)`，断言取 `logCollector.getAllLogs()`。

```dart
// ① 200 全参：message == 'GET https://a.b/x -> 200 (128ms)'；level==info；source==network；
//    tag=='network'；extra.keys == {method,url,statusCode,durationMs,requestSummary,responseSummary}
//    （含 null 值键）；error/stackTrace 落 LogEntry 同名字段
// ② 推导：statusCode 404 → warning；500 → error；null → error；2xx/3xx → info
// ③ 显式覆盖：statusCode 200 + level: LogLevel.error → 条目 level==error
// ④ 自定义 tag 透传；缺省 'network'
// ⑤ FAILED 带 error：'POST https://a.b/y -> FAILED (SocketException…截断)'——
//    error.toString() 超 120 字符时截断到 120；error 为 null → 'POST https://a.b/y -> FAILED'
// ⑥ round-trip：entry.toJson() → LogEntry.fromJson → extra 仍恒六键（null 值键存活）
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/log_collector_network_test.dart`
Expected: FAIL（`network` 未定义）

- [ ] **Step 3: 实现**

格式钉死（无 error 时省略括号、`FAILED` 关键字兜底——r3-#3「括号缺省 'FAILED'」的钉定解读）：

```dart
static String _networkMessage(String method, String url, int? statusCode,
    int? durationMs, Object? error) {
  if (statusCode != null) {
    // durationMs 为 null 时省略耗时段
    return durationMs != null
        ? '$method $url -> $statusCode (${durationMs}ms)'
        : '$method $url -> $statusCode';
  }
  return error != null
      ? '$method $url -> FAILED (${_truncate(error.toString(), 120)})'
      : '$method $url -> FAILED';
}
// _levelFromStatusCode: null→error; >=500→error; 400-499→warning; 其余→info
// extra 恒六键 Map 字面量；_truncate(s, 120)：超长截 120 字符
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/log_collector_network_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**（宪法 §二：不自动提交；提示「Task 1 完成，变更留待审阅」）

---

### Task 2: `LogSource.route` + `RouteLogObserver`

**Files:**
- Modify: `lib/log_collector/log_entry.dart`（`LogSource` 枚举**末位**追加 `route`——防既有 index 漂移）
- Create: `lib/log_collector/route_log_observer.dart`
- Test: `test/log_collector/route_log_observer_test.dart`

**Interfaces:**
- Consumes: `NavigatorObserver`（Flutter 原生）、`LogEntry` 构造。
- Produces: `class RouteLogObserver extends NavigatorObserver`，构造 `RouteLogObserver({Future<void> Function(LogEntry entry)? onEntry})`（null 时默认 `logCollector.collect`）；`static const String panelRouteName = 'cutils_log_viewer'`。

- [ ] **Step 1: 写失败测试**

无需真 Navigator——直接构造 `MaterialPageRoute` 调 `observer.didPush(route, oldRoute)`。注入 sink 录制：

```dart
// ① didPush(命名路由 '/home') → 条目 source==route、tag=='route'、level==info、
//    message=='push: /home'
// ② didPop → 'pop: /home'；didReplace('/a'→'/b') → 'replace: /a -> /b'；
//    didRemove → 'remove: /home'
// ③ 匿名路由（settings.name == null）→ message 含 route.runtimeType
// ④ 自指忽略：didPush(RouteSettings(name: 'cutils_log_viewer')) → sink 不收到条目；
//    didPop 面板路由、didReplace 旧路由为面板路由、didRemove 面板路由同理
// ⑤ onEntry 注入生效（默认走 collector 的路径由 example 验收覆盖）
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/route_log_observer_test.dart`
Expected: FAIL（`RouteLogObserver` 未定义；`LogSource.route` 不存在）

- [ ] **Step 3: 实现**

条目构造：`source: LogSource.route, tag: 'route', level: LogLevel.info`；标签函数 `route.settings.name ?? route.runtimeType`（spec「匿名路由显示 runtimeType」）；**任一涉事路由**（didPush 的新路由 / didPop 的路由 / didReplace 的新旧两路由 / didRemove 的路由）`settings.name == panelRouteName` 即跳过。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/route_log_observer_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 3: `ViewerBridgeOutput` 桥接输出

**Files:**
- Create: `lib/log_collector/view/viewer_bridge_output.dart`
- Test: `test/log_collector/viewer_bridge_output_test.dart`

**Interfaces:**
- Consumes: `LogOutput` 基类（`output` / `dispose`，`isConsole` 默认 false——**不 override**）。
- Produces: `class ViewerBridgeOutput extends LogOutput`：`Stream<LogEntry> get stream`（broadcast）；`output` 即 `stream.add(entry)`；`dispose` 关流。

- [ ] **Step 1: 写失败测试**

```dart
// ① logCollector.initialize(内存 only) + addOutput(bridge)；
//    collect 两条（其一 suppressConsole: true）→ pumpUntil → stream 收到两条
//    （isConsole 保持默认 false 的语义证明）
// ② dispose 后 stream 完成（onDone 回调触发）
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/viewer_bridge_output_test.dart`
Expected: FAIL（类未定义）

- [ ] **Step 3: 实现**

`StreamController<LogEntry>.broadcast()`；`output` 为 `async` 空转 + `_controller.add(entry)`（不 await 消费者）。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/viewer_bridge_output_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 4: 装配层 `loadViewerLogs`（D7 落点）

**Files:**
- Create: `lib/log_collector/view/log_viewer_data.dart`
- Test: `test/log_collector/log_viewer_data_test.dart`

**Interfaces:**
- Consumes: `logCollector.getAllLogs()`（[log_collector.dart:216-229](../../../lib/log_collector/log_collector.dart)，无参全语义）。
- Produces: `Future<List<LogEntry>> loadViewerLogs({DateTime? windowStart, LogLevel? minLevel})`——`getAllLogs` → 稳定键去重（timestamp+level+tag+message+source，保留首现）→ `windowStart` 过滤（`timestamp >= windowStart`）→ 阈值过滤（`level.index >= minLevel.index`）→ 按 `timestamp` **升序**返回。面板显示时自行倒序。

- [ ] **Step 1: 写失败测试**

文件存储用例需 PathProvider 打桩——沿 `test/file/file_utils_test.dart` 的 `MockPathProviderPlatform` 模式（`getApplicationDocumentsPath`/`getTemporaryPath` 等指向 `Directory.systemTemp` 下专用子目录，`tearDownAll` 清理）：

```dart
// ① 去重（r2-#1 核心）：initialize(enableFileStorage: true) → collect 3 条 →
//    logCollector 侧 flushForTesting() → loadViewerLogs() → 恰 3 条无重复
// ② 阈值 ≥：seed verbose/debug/info/warning 各 1 → loadViewerLogs(minLevel: LogLevel.warning)
//    → 恰 2 条（info 以下被滤）
// ③ 时间窗：LogEntry 显式 timestamp（1h 前 / 5min 前）→ windowStart = 30min 前 → 恰 1 条
// ④ 升序：乱序 collect → 返回 timestamp 升序
// ⑤ 稳定键含 source（r3-#4）：同 timestamp+level+tag+message、source 不同（custom vs debugPrint）
//    → 两条都保留
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/log_viewer_data_test.dart`
Expected: FAIL（函数未定义）

- [ ] **Step 3: 实现**

稳定键字符串：`'${e.timestamp.millisecondsSinceEpoch}|${e.level.name}|${e.tag}|${e.message}|${e.source.name}'`；`LinkedHashSet` 按键保序去重后走两级过滤与 `sort`。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/log_viewer_data_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 5: 视觉常量 + 条目卡片

**Files:**
- Create: `lib/log_collector/view/log_viewer_theme.dart`
- Create: `lib/log_collector/view/log_viewer_entry_tile.dart`
- Test: `test/log_collector/log_viewer_entry_tile_test.dart`（widget test）

**Interfaces:**
- Consumes: `LogEntry`、spec §4 视觉规格表。
- Produces: `class LogViewerTheme`：`static const Color backgroundColor = Color(0xFF1E1E1E)`；`static Color colorOf(LogLevel level)`（六色映射）；`static Color statusColorOf(int? statusCode)`（2xx→`#81C784`、4xx→`#FFB74D`、5xx→`#E57373`、null/其他→`#9E9E9E`）。`class LogViewerEntryTile extends StatelessWidget`：`const LogViewerEntryTile({super.key, required this.entry})`。

- [ ] **Step 1: 写失败测试（widget）**

```dart
// ① error 条目：卡片内级别徽章文本 'ERROR'，徽章底色 == Color(0xFFE57373)
//    （徽章用 Key 'log_viewer_level_badge' 定位，Container color 断言）
// ② 网络卡（extra 含 'method' 键即判为网络条目）：显示 method 徽章 'GET'、url、
//    状态码 '200'（statusColorOf 着色）、耗时 '128ms'
// ③ 点击卡片展开：stackTrace 文本可见（等宽字体区）；再点收起
// ④ LogViewerTheme.colorOf 六档映射与 statusColorOf 四分支（纯值断言）
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/log_viewer_entry_tile_test.dart`
Expected: FAIL（类未定义）

- [ ] **Step 3: 实现**

卡片结构：行 1 = `HH:mm:ss.SSS` 时间 + 级别徽章 + tag 芯片 + 单行 message（ellipsis）；fatal 左侧色条加粗（6px vs 常规 3px）；`InkWell` 点击展开详情（完整 message / error / 堆栈等宽 / extra 逐键值行）。网络卡复用同骨架：method 徽章替换级别徽章位置、附状态码与耗时。样式细节（圆角、内边距）实现者自定，颜色一律取 `LogViewerTheme`。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/log_viewer_entry_tile_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 6: 面板页

**Files:**
- Create: `lib/log_collector/view/log_viewer_panel.dart`
- Test: `test/log_collector/log_viewer_panel_test.dart`（widget test）

**Interfaces:**
- Consumes: `loadViewerLogs`（Task 4）、`LogViewerTheme`/`LogViewerEntryTile`（Task 5）、`logCollector.exportLogs()`（现成）。
- Produces: `class LogViewerPanel extends StatefulWidget`：`const LogViewerPanel({super.key, this.liveUpdates, this.initialMinLevel})`；`final Stream<LogEntry>? liveUpdates`（null = 不做实时刷新——Task 7 注入 bridge stream）；`final LogLevel? initialMinLevel`。

- [ ] **Step 1: 写失败测试（widget）**

seed 方式：`logCollector.initialize`（内存 only、`minLevel: LogLevel.verbose`）→ `collect` 固定条目（可显式 timestamp）→ `pumpWidget(MaterialApp(home: LogViewerPanel()))` → `await` 首屏装配完成（panel 暴露 `Future<void> loaded` 或按 Key 轮询）：

```dart
// ① 显示 3 条 seed 条目（按 tag 文本 finder）
// ② 关键词过滤（面板本地）：搜索框输入 'needle' → 列表恰 1 行（r3-#2 归属）
// ③ 级别阈值（经装配层）：下拉选 warning → info 条目消失（r2-#15 / r3-#2 归属）
// ④ liveUpdates 注入 StreamController 再 emit 一条 → 200ms 合帧后列表出现新行；
//    dispose 不抛错
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/log_viewer_panel_test.dart`
Expected: FAIL（类未定义）

- [ ] **Step 3: 实现**

- 工具栏：`TextField`（搜索，面板本地 `message/tag` contains）+ `DropdownButton<LogLevel?>`（全部~fatal 阈值，变更后**重拉装配层**）+ 时间窗切换（`最近 1 小时` / `全部`——默认 1 小时，`windowStart = DateTime.now().subtract(1h)`）+ 导出 `IconButton`（`exportLogs()` → SnackBar `已导出: <path>`；null → `导出失败`）。
- 列表：`ListView.builder`，装配结果**倒序**（最新在上）。
- 实时刷新：订阅 `liveUpdates`，**丢弃式节流**——收到事件置 dirty 并启动 200ms 单发 `Timer`，到期重拉装配层；`dispose` 取消订阅与 Timer。
- `Scaffold.backgroundColor = LogViewerTheme.backgroundColor`，AppBar/文字用深色系。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/log_viewer_panel_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 7: 悬浮球 + `LogViewerController` + `attachViewer`

**Files:**
- Create: `lib/log_collector/view/log_viewer.dart`
- Test: `test/log_collector/log_viewer_test.dart`（widget test）

**Interfaces:**
- Consumes: `ViewerBridgeOutput`（Task 3）、`LogViewerPanel`（Task 6）、`RouteLogObserver.panelRouteName`（Task 2）、`logCollector.addOutput/removeOutput`。
- Produces: `class LogViewerController`：`static void attach({required GlobalKey<NavigatorState> navigatorKey})`（创建共享 `ViewerBridgeOutput` 并 `addOutput` 注册）；`static void detach()`（移除球与桥接输出）；`static void showBall()` / `static void hideBall()`；`static Stream<LogEntry>? get stream`（桥接流，面板路由注入用）。顶层 `void attachViewer({required GlobalKey<NavigatorState> navigatorKey})` → `LogViewerController.attach`。测试可见常量球 Key `'cutils_log_viewer_ball'`。

- [ ] **Step 1: 写失败测试（widget）**

```dart
// ① attach 后球出现：pumpWidget(MaterialApp(navigatorKey: key, home: Scaffold())) →
//    attach → pump → find.byKey('cutils_log_viewer_ball') 命中（Overlay 内）
// ② hideBall → 消失；showBall → 复现
// ③ detach → 消失，且可重新 attach
// ④ 首帧前 attach（先 attachViewer(key) 再 pumpWidget MaterialApp）→
//    pump 两帧后球出现（r2-#13 时序：不抛错、不丢球）
// ⑤ 点击球 → push 面板（捕获 push 的 RouteSettings.name == 'cutils_log_viewer'）且球隐藏
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/log_collector/log_viewer_test.dart`
Expected: FAIL（类未定义）

- [ ] **Step 3: 实现**

- **attach 时序**（r2-#13）：`currentState == null` 时 `addPostFrameCallback` 逐帧重试，上限 300 帧后 `debugPrint` 提示并放弃（不抛错、不静默——有日志）。
- 球：`OverlayEntry` + `AnimatedPositioned`，56px 圆形半透明底 + `Icons.bug_report`；`onPanUpdate` 跟手、`onPanEnd` 吸最近左右边；点击 → `navigatorKey.currentState!.push(MaterialPageRoute(fullscreenDialog: true, settings: RouteSettings(name: RouteLogObserver.panelRouteName), builder: (_) => LogViewerPanel(liveUpdates: LogViewerController.stream)))`，push 前 `hideBall()`，push future `.then` 后 `showBall()`（面板关闭复现球）。
- 面板打开时球隐藏 = push 时的 hideBall（OverlayEntry 置顶本会遮路由此为体验项）。

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/log_collector/log_viewer_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 8: 导出面接入 barrel

**Files:**
- Modify: `lib/log_collector/log_collector_export.dart`（「查看器」分组追加 7 行 export）
- Modify: `test/cutils_barrel_test.dart`（沿既有 group 风格补新符号断言）

**Interfaces:**
- Consumes: Task 2-7 全部新公开符号。
- Produces: `package:cutils/cutils.dart` 可解析全部新符号（导出面正式发布）。

- [ ] **Step 1: 补 barrel 测试（失败）**

在 `test/cutils_barrel_test.dart` 沿既有「barrel 导出关键公开符号」写法补一组：`RouteLogObserver`、`ViewerBridgeOutput`、`LogViewerController`、`attachViewer`、`loadViewerLogs`、`LogViewerPanel`、`LogViewerEntryTile`、`LogViewerTheme` 各一行符号解析断言（具体写法照该文件现成 group）。

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/cutils_barrel_test.dart`
Expected: FAIL（未导出）

- [ ] **Step 3: 补 export**

`log_collector_export.dart` 追加（注释分组「// 查看器」）：

```dart
export 'route_log_observer.dart';
export 'view/log_viewer.dart';
export 'view/log_viewer_data.dart';
export 'view/log_viewer_panel.dart';
export 'view/log_viewer_entry_tile.dart';
export 'view/log_viewer_theme.dart';
export 'view/viewer_bridge_output.dart';
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/cutils_barrel_test.dart`
Expected: PASS

- [ ] **Step 5: 任务完成提示**

---

### Task 9: example 示范（dio 适配器 + 挂球 + 路由 observer）

**Files:**
- Modify: `example/pubspec.yaml`（`dio`——**需求方 2026-10-27 已授权**；`cd example && flutter pub add dio`）
- Create: `example/lib/network_log_dio_adapter.dart`
- Create: `example/lib/demos/network_log_demo.dart`
- Modify: `example/lib/main.dart`

**Interfaces:**
- Consumes: `LogCollectorHelper.network()`（Task 1）、`attachViewer` / `RouteLogObserver`（Task 2/7）、`LogViewerController`（Task 7）。
- Produces: 可抄走的宿主接入示范（README 将引用）。

- [ ] **Step 1: 适配器**

```dart
// example/lib/network_log_dio_adapter.dart
// class NetworkLogDioAdapter extends Interceptor：
//   onRequest  → options.extra['cu_stopwatch'] = Stopwatch()..start()；
//                requestSummary = 摘要（headers 之外的关键信息，截断）
//   onResponse → LogCollectorHelper.network(method, uri, statusCode: response.statusCode,
//                durationMs: stopwatch.elapsedMilliseconds,
//                requestSummary:…, responseSummary:…)
//   onError    → network(method, uri, statusCode: err.response?.statusCode,
//                error: err.requestOptions.extra 之外的异常对象（err.error / err.message），
//                stackTrace: err.stackTrace, requestSummary:…)
// 摘要截断复用 120 字符惯例（适配器内自写小函数）
```

- [ ] **Step 2: demo 页 + 挂接**

`network_log_demo.dart`：三个按钮——成功（GET `https://httpbin.org/get`）、404（`https://httpbin.org/status/404`）、连接失败（无效 host），统一经带 `NetworkLogDioAdapter` 的 Dio 实例发请求，页面下方显示最近一次请求结果文案。`main.dart`：`main()` 改 async——`WidgetsFlutterBinding.ensureInitialized()` → `LogCollectorHelper.quickInitialize()` → `runApp`；`MyApp` 持 `final _navigatorKey = GlobalKey<NavigatorState>()`，`MaterialApp(navigatorKey: _navigatorKey, observers: [RouteLogObserver()], …)`；`_HomePage initState`（StatefulWidget 化）或首页入口处 `attachViewer(navigatorKey: _navigatorKey)`；demos 列表加「网络日志」入口。

- [ ] **Step 3: 验证**

Run: `cd example && flutter pub get && flutter analyze`
Expected: 零 warning

Run: `cd example && flutter test`（example 若无测试则确认 analyze 通过即可）
Expected: PASS / 无测试文件

- [ ] **Step 4: 任务完成提示**

---

### Task 10: README + 定位描述 + 版本收尾

**Files:**
- Modify: `lib/log_collector/README.md`（追加「日志查看器」节）
- Modify: `.claude/memory/NAVIGATION.md`（log_collector 行补充 viewer 一句）
- Modify: `.claude/memory/PROJECT.md` §七（定位句「纯 Dart 工具模块」→「含可选日志查看器 UI」，r2-#20）
- Modify: `CHANGELOG.md` + `pubspec.yaml:3`（0.4.0 → 0.5.0）

- [ ] **Step 1: README 查看器节**

内容四块：① `attachViewer(navigatorKey:)` 最小接入示例（含「宿主必须配 navigatorKey」约束）；② `network()` 契约表（签名 + extra 恒六键 + statusCode 推导表）；③ 路由接入（原生 Navigator `observers:` 直挂；go_router / auto_route 话术**逐字**：「机制兼容预期（NavigatorObserver 为 Flutter 原生接口）——未实测」）；④ EventChannel 原生日志上报协议位预留说明（本期不实现）。

- [ ] **Step 2: 定位描述同步**

NAVIGATION.md log_collector 行补「含可选日志查看器（悬浮球+面板，`view/` 子目录）」；PROJECT.md §七 末尾加一句定位演进说明（引用 decisions/2026-10-27-log-viewer.md）。

- [ ] **Step 3: CHANGELOG + 版本**

`pubspec.yaml` `version: 0.5.0`；CHANGELOG 按顶层 barrel 口径：

```markdown
## 0.5.0
* feat: 日志查看器（悬浮球 + 面板）——新增 view/ 系列与 RouteLogObserver，
  经 log_collector_export.dart 进入顶层 barrel 导出面（新增公开符号：
  attachViewer / LogViewerController / loadViewerLogs / ViewerBridgeOutput /
  LogViewerPanel / LogViewerEntryTile / LogViewerTheme / RouteLogObserver）
* feat: LogCollectorHelper.network() 统一网络打点（statusCode 推导级别、extra 恒六键）
* feat: LogSource 枚举新增 route 值（不调用新 API 的下游零感知）
```

- [ ] **Step 4: 全量验证硬门**

Run: `dart analyze` → 零 warning
Run: `flutter test` → 全绿
Run: `cd example && flutter analyze` → 零 warning

- [ ] **Step 5: 交付提示**

汇报验收剩余项（需真机/桌面环境，§6.1 #3/#4/#5）：example Android + 桌面其一实测四类日志呈现 / 拖拽吸边 / 搜索 / 导出 / 不挂球无 UI；并提示需求方可提交。

---

## Self-Review 记录

1. **Spec 覆盖**：D1-D9 逐条有归属——D4→Task 1、D5+自指→Task 2、D6→Task 3、D7→Task 4、D3 视觉→Task 5、面板（只读/导出/搜索/时间窗/虚拟化）→Task 6、D2+D8（球/开关/时序/controller 四职责）→Task 7、barrel 口径→Task 8、§9-2 dio 授权+D5 README 话术→Task 9、r2-#20 定位+0.5.0→Task 10；§6.2 七用例 → Task 1（契约）/2（observer+自指）/3（桥接）/4（去重）/6（过滤）/7（开关，自动化面）+ example 实测（Task 10 收尾提示）。
2. **Step 扫描**：每个实现步骤只留签名 + 格式钉定值，widget 样式细节（圆角/内边距）明示实现者自定；无 TBD。
3. **类型一致**：`loadViewerLogs({DateTime? windowStart, LogLevel? minLevel})` Task 4 定义 = Task 6 消费；`RouteLogObserver.panelRouteName` Task 2 定义 = Task 7 消费；`LogViewerController.stream` Task 7 定义 = 面板路由注入（Task 7 内闭合）；面板 `liveUpdates` Task 6 定义 = Task 7 push 处注入——无名字漂移。
4. **Review Focus**：五条失败面全部有归属任务与测试（见各 Task Step 1 编号注记）。
5. **比例**：计划 ≈ spec 体量，全部为签名/断言/命令，无成段实现代码。
