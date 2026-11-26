# 全工程评审批 1 修复 Implementation Plan

> **For agentic workers:** 本计划按 superpowers:executing-plans inline 执行（大档 fresh implementer 因网关 429 降级，已记 Gate 例外台账 2026-11-26）。Steps 用 checkbox（`- [ ]`）跟踪。

**Goal:** 落实《评审-code-2026-11-25-full-project》裁决区 D1–D7 中的批 1 范围：P0 四条（日志子系统）＋ P1-1 营业日 UTC、P1-2 UUID v5 缓存键、P1-3 小键盘识别、P1-5 轮转收尾（并入 P0-1 文件），外加 P1-15（CHANGELOG 补录）。

**Spec:** `docs/评审-code-2026-11-25-full-project.md`（裁决记录：`.claude/memory/.review-ledger` fid `fullreview D1`–`D7`）

**Tech Stack:** 纯 Dart；零新依赖（`dart:developer` 为 SDK 自带）。

## Global Constraints

- **实施者不执行任何 `git commit`**（宪法 §二；评审包 = 工作区 diff，收尾提示需求方提交）。
- `dart format`（改动文件）→ `dart analyze` 零 warning → `flutter test` 全绿为硬门。
- 公开 API 新增（`LogEntry.seq`）带中文 Dartdoc；import 分组头注释、作者头随既有文件。
- 探针复跑：`/tmp/cutils_review/probe_logloop_test.dart` 的 A（getAllLogs 翻倍）、B（chmod 只读盘回环）、D（失败 init 叠加＋dispose 失声）三组，期望值随修复更新。
- 本任务收尾档：重型（大档；独立终审降级为 checklist 自审＋diff 人工审，Gate 例外台账已记）。

## Review Focus

1. **seq 跨会话碰撞**：计数器若从 0 起，同日重启进程后新会话 seq 1..N 与文件里旧会话 seq 1..N 撞号 → 误去重丢旧条目。→ 计数器以 `DateTime.now().microsecondsSinceEpoch` 为基（Task 3），跨进程唯一。
2. **回滚不 dispose 输出器**：对齐 `removeOutput` 语义（只摘不释放），调用方重试复用同一实例不受影响。
3. **坏 sink 置空先行**：flush/close 抛错前先把 `_fileSink` 置 null，`_openSink` 非空短路才不会把日志永久写进坏 sink。
4. **UTC 折算位置**：`toLocal()` 在 cutoff 解析之前、`cutoffTime == null` 早退之后（无 cutoff 路径行为零变化）。

---

### Task 1: P0-1＋P1-5 — LogStorage 失败路径与轮转收尾

**Files:** `lib/log_collector/log_storage.dart`

- [x] 加 `import 'dart:developer' as developer;`（Dart imports 组内、dart:convert 与 dart:io 之间）。
- [x] `:169`、`:195` 的 `debugPrint('LogStorage: …')` → `developer.log(...)`（失败日志不再被 DebugPrintInterceptor 拦回采集管线形成回环）。
- [x] `_rotateLogFile()` 重构（对齐 `log_output.dart:194-207` 先置空纪律）：`_fileSink` 先置 null 再 flush/close（各自 try/catch）；`file.delete()` 单条 try/catch（一条删失败不阻断轮转）；末尾新文件簿记（`_currentLogFile` / `_currentFileSize = 0`）必达。

### Task 2: P0-3 — ExceptionInterceptor 转发链

**Files:** `lib/log_collector/log_interceptor.dart:130-141`

- [x] `PlatformDispatcher.instance.onError` 处理器改为：先 `_previousPlatformOnError?.call(error, stack) ?? true` 取 `handled`，再 collect，返回 `handled`（镜像 FlutterError 分支 `:111-128` 的先转发后采集）。

### Task 3: P0-2 — LogEntry.seq 去重

**Files:** `lib/log_collector/log_entry.dart`、`lib/log_collector/log_collector.dart`、`lib/log_collector/log_storage.dart`（getLogs 合并段）

- [x] `LogEntry` 新增公开可变字段 `int seq = 0`（中文 Dartdoc：collector 分配 / 0 = 旧文件条目不参与去重）；构造参数、`toJson` 写 `'seq'`、`fromJson` 读 `as int? ?? 0`。
- [x] `LogCollector` 新增 `int _seqCounter = DateTime.now().microsecondsSinceEpoch;`（跨会话唯一基），`collect()` 队列上限检查之后入队之前 `entry.seq = ++_seqCounter;`。
- [x] `LogStorage.getLogs` 合并段：内存 seq 集合（>0）先建，文件条目 seq 命中集合的跳过；seq 0 照常保留。`export` 走 `getLogs` 自动受益。

### Task 4: P0-4 — initialize 失败回滚

**Files:** `lib/log_collector/log_collector.dart:88-120`

- [x] `_initializeInternal` 进入时记录基线（`_config` / `_storage` / 两列表长度）；`start` 成功的拦截器记入 `startedInterceptors`。
- [x] catch 分支：`startedInterceptors` 逐一 `stop()`（try/catch 走 developer.log），新增区间 `removeRange`（拦截器 / 输出器均不 dispose，对齐 removeOutput 语义），还原 `_config` / `_storage`，`rethrow`。`finally { _initFuture = null; }` 保持不变。

### Task 5: P1-1 — getBusinessDate UTC 折算

**Files:** `lib/datetime/date_utils.dart:898-928`、`test/datetime/business_date_test.dart`

- [x] `cutoffTime == null` 早退之后、cutoff 解析之前：`final checkout = checkoutTime.toLocal();`，后续年月日与比较全部用 `checkout`；Dartdoc 补一句 UTC 输入按本地时区折算。
- [x] 测试新增 B4 组：UTC 输入与其 `toLocal()` 等价输入结果一致（回归锚：修复前两者不同）；含 04:00 日切线邻域用例。

### Task 6: P1-2 — generateV5 缓存键

**Files:** `lib/identifier/uuid_utils.dart:26-34`、`test/identifier/uuid_utils_test.dart`

- [x] 缓存键 `'$namespace|$name'`；上限 `_maxCacheEntries = 1024`，超出逐出最旧（LinkedHashMap 插入序 `keys.first`）。
- [x] 测试：同 name 不同 namespace 不串台（各自缓存命中）；>1024 个不同 name 全部返回合法 UUID（逐出路径跑通）。

### Task 7: P1-3 — 小键盘识别

**Files:** `lib/system/keyboard_util.dart:30-80`、`test/system/keyboard_util_test.dart`（新建）

- [x] `keyId > 255` 分支内先做小键盘三段解析（character → `_normalKeyEventMap[physicalKey]` → `_numKeyEventMap[keyLabel]`），全落空才返回空串；`:39` 注释错字「下面面」→「下面」；方法 Dartdoc 顺序说明同步更新。
- [x] 新测试：numpad0-9 / Add / Subtract / Decimal（character 空走映射、非空走 character）；回归组 keyA→a、digit1→1、enter→''、F5（高位不可识别键）→''。

### Task 8: P1-15 — CHANGELOG 补录

**Files:** `CHANGELOG.md`（0.6.0 未发布节）

- [x] 补既有未录改动：`RegexUtils.isMobileExact` 的 `newSegments` 参数、`RegexUtils.getMatches`（工作区已有实现，此前漏记）。
- [x] 补本批 7 组 fix 条目（P0-1/P1-5、P0-2、P0-3、P0-4、P1-1、P1-2、P1-3），措辞按实际行为面。

### Task 9: 验证与收尾

- [x] `dart format` 改动文件 → `dart analyze`（零 warning）→ `flutter test` 全量全绿。
- [x] 复跑探针 A/B/D（`/tmp/cutils_review/`），期望：A 去重后 3 条；B debugPrint 计数恒 0、pendingLogCount 有界、真实日志照常入库；D 输出不叠加、dispose 后真实 debugPrint 恢复。
- [x] `git status` + 全量 diff 呈交；hook 队列文件清零；不提交（等需求方指令）。
