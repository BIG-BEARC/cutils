// Task 6 — 全屏日志面板 `LogViewerPanel`：工具栏（搜索 / 级别阈值 / 时间窗 /
// 导出）+ 虚拟化列表（装配结果倒序，最新在上）+ liveUpdates 丢弃式 200ms 节流
// 实时刷新。过滤归属（设计 r3-#2）：关键词在面板本地，窗口/阈值经装配层。
//
// Strict TDD：本文件先于实现落盘，按简报 Step 2 预期 FAIL（`LogViewerPanel`
// 未定义）后再实现 `lib/log_collector/view/log_viewer_panel.dart` 转绿。
//
// seed 方式（简报钉定）：`logCollector.initialize`（内存 only、
// `minLevel: LogLevel.verbose`）→ `collect` 显式 timestamp 条目 →
// `pumpWidget(MaterialApp(home: LogViewerPanel()))` → await 面板 State 的
// `loaded` Future 等首屏装配完成。
//
// 排空说明：内存 only 管线（collect → 队列 → store）不含任何真实 Timer，全部
// 经微任务推进——testWidgets 的 FakeAsync 下用 `await Future.value()` 循环排空
// （禁用 `Future.delayed`：真实延迟 Timer 在假时钟上永不推进会挂死）。测试体内
// 收尾 `logCollector.dispose()` 取消存储 flush 周期 Timer，避免结束时 pending
// timer 报错。

// Dart imports:
import 'dart:async';
import 'dart:io';

// Flutter imports:
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/log_collector_config.dart';
import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/log_storage.dart';
import 'package:cutils/log_collector/view/log_viewer_entry_tile.dart';
import 'package:cutils/log_collector/view/log_viewer_panel.dart';

/// 内存 only 配置（简报钉定：enableFileStorage false + minLevel verbose，
/// 无文件 IO 也就无需打桩 path_provider）。
const LogCollectorConfig _memoryOnlyConfig = LogCollectorConfig(
  enableFileStorage: false,
  enableMemoryStorage: true,
  autoCleanExpiredLogs: false,
  minLevel: LogLevel.verbose,
);

/// 固定 seed：3 条（2 info + 1 warning），显式 timestamp（3/2/1 分钟前）——
/// 均在默认「最近 1 小时」窗口内，且时间互差保证倒序可断言。
List<LogEntry> _seedEntries() {
  final now = DateTime.now();
  return [
    LogEntry(
      level: LogLevel.info,
      tag: 'alpha',
      message: 'needle found in haystack',
      timestamp: now.subtract(const Duration(minutes: 3)),
    ),
    LogEntry(
      level: LogLevel.info,
      tag: 'beta',
      message: 'plain message two',
      timestamp: now.subtract(const Duration(minutes: 2)),
    ),
    LogEntry(
      level: LogLevel.warning,
      tag: 'gamma',
      message: 'watch out',
      timestamp: now.subtract(const Duration(minutes: 1)),
    ),
  ];
}

/// 初始化 + seed + 微任务排空（见文件头说明：pumpWidget 前必须排空，
/// 首屏装配才能看到 seed）。
Future<void> _seedCollector() async {
  await logCollector.initialize(config: _memoryOnlyConfig);
  for (final entry in _seedEntries()) {
    await logCollector.collect(entry);
  }
  await _drainQueue();
}

/// 微任务轮转排空存储队列；队列清空后最后一条 store 仍在 flight，补若干轮。
Future<void> _drainQueue() async {
  for (var i = 0; i < 200 && logCollector.pendingLogCount > 0; i++) {
    await Future<void>.value();
  }
  for (var i = 0; i < 20; i++) {
    await Future<void>.value();
  }
}

/// 取面板 State——`loaded` 暴露首屏/最近一次重拉完成时机。
LogViewerPanelState _panelState(WidgetTester tester) =>
    tester.state<LogViewerPanelState>(find.byType(LogViewerPanel));

/// 等首屏装配完成并渲染一帧。
Future<void> _pumpFirstFrame(WidgetTester tester) async {
  await _panelState(tester).loaded;
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LogViewerPanel', () {
    setUp(() async {
      await logCollector.dispose();
    });
    tearDown(() async {
      await logCollector.dispose();
    });

    testWidgets('① 首屏显示 3 条 seed 条目（tag finder），倒序最新在上', (
      tester,
    ) async {
      await _seedCollector();

      await tester.pumpWidget(
        const MaterialApp(home: LogViewerPanel()),
      );
      await _pumpFirstFrame(tester);

      // 按 tag 文本 finder（简报钉定断言面）
      expect(find.text('alpha'), findsOneWidget);
      expect(find.text('beta'), findsOneWidget);
      expect(find.text('gamma'), findsOneWidget);
      expect(find.byType(LogViewerEntryTile), findsNWidgets(3));

      // 倒序：gamma（1 分钟前，最新）在最上，alpha（最旧）在最下
      final gammaDy = tester.getTopLeft(find.text('gamma')).dy;
      final betaDy = tester.getTopLeft(find.text('beta')).dy;
      final alphaDy = tester.getTopLeft(find.text('alpha')).dy;
      expect(gammaDy < betaDy, isTrue, reason: '最新条目在上');
      expect(betaDy < alphaDy, isTrue, reason: '较旧条目在下');

      await logCollector.dispose();
    });

    testWidgets('② 关键词过滤（面板本地）：搜索 needle 后列表恰 1 行', (
      tester,
    ) async {
      await _seedCollector();

      await tester.pumpWidget(
        const MaterialApp(home: LogViewerPanel()),
      );
      await _pumpFirstFrame(tester);

      await tester.enterText(
        find.byKey(const Key('log_viewer_search_field')),
        'needle',
      );
      await tester.pump();

      // 面板本地 contains 过滤：message 命中的 alpha 留存，beta/gamma 消失
      expect(find.byType(LogViewerEntryTile), findsOneWidget);
      expect(find.text('alpha'), findsOneWidget);
      expect(find.text('beta'), findsNothing);
      expect(find.text('gamma'), findsNothing);

      await logCollector.dispose();
    });

    testWidgets('③ 级别阈值（经装配层）：下拉选 warning 后 info 条目消失', (
      tester,
    ) async {
      await _seedCollector();

      await tester.pumpWidget(
        const MaterialApp(home: LogViewerPanel()),
      );
      await _pumpFirstFrame(tester);

      // 打开级别下拉 → 选 warning（r2-#15 阈值 >= 语义 / r3-#2 装配层归属）
      await tester.tap(find.byKey(const Key('log_viewer_level_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('warning'));
      await tester.pumpAndSettle();
      await _panelState(tester).loaded;
      await tester.pump();

      expect(find.byType(LogViewerEntryTile), findsOneWidget);
      expect(find.text('alpha'), findsNothing, reason: 'info < warning 被滤');
      expect(find.text('beta'), findsNothing, reason: 'info < warning 被滤');
      expect(find.text('gamma'), findsOneWidget, reason: 'warning 边界保留');

      await logCollector.dispose();
    });

    testWidgets('④ liveUpdates 丢弃式节流：emit 后 200ms 合帧出新行；dispose 不抛错', (
      tester,
    ) async {
      await _seedCollector();
      final controller = StreamController<LogEntry>.broadcast();

      await tester.pumpWidget(
        MaterialApp(home: LogViewerPanel(liveUpdates: controller.stream)),
      );
      await _pumpFirstFrame(tester);
      expect(find.byType(LogViewerEntryTile), findsNWidgets(3));

      // 新条目先进存储（真实链路里 collect 分发时桥接输出器才广播——测试把
      // 存储与信号两条线独立触发），再向 liveUpdates emit 事件
      final live = LogEntry(
        level: LogLevel.error,
        tag: 'delta',
        message: 'live entry arrives',
        timestamp: DateTime.now(),
      );
      await logCollector.collect(live);
      await _drainQueue();

      controller.add(live);
      // 先微任务送达监听器（节流 Timer 创建），再推 200ms 让 Timer 到期重拉
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('delta'), findsOneWidget, reason: '200ms 合帧重拉后新行出现');
      expect(find.byType(LogViewerEntryTile), findsNWidgets(4));

      // dispose 不抛错：换树触发面板 dispose（取消订阅与节流 Timer）
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.close();
      await logCollector.dispose();
    });

    testWidgets('⑤ 导出（空日志）：null ≠ 失败，提示「暂无日志可导出」', (
      tester,
    ) async {
      // 仅初始化不 seed——装配结果为空，exportLogs 返回 null（非异常）。
      await logCollector.initialize(config: _memoryOnlyConfig);
      await _drainQueue();

      await tester.pumpWidget(
        const MaterialApp(home: LogViewerPanel()),
      );
      await _pumpFirstFrame(tester);

      await tester.tap(find.byKey(const Key('log_viewer_export_button')));
      await tester.pump();

      expect(find.text('暂无日志可导出'), findsOneWidget);
      expect(find.text('导出失败'), findsNothing);

      await logCollector.dispose();
    });

    testWidgets('⑥ 导出（存储层抛错）：捕获并提示「导出失败」，不外抛', (
      tester,
    ) async {
      // 无桩环境下 getTemporaryDirectory 平台通道回包在 FakeAsync 永不到达
      // （Future 停滞而非抛错，无法触发异常路径），改经既有 storageForTesting
      // 缝注入抛错存储（同 wave_b _SpyStorage 工艺，非 path_provider 打桩）。
      // 不走 collector.initialize：避免真实 storage 的 flush 周期 Timer 被缝
      // 替换后成孤儿（测试结束 pending timer 报错）；裸 storage 未初始化、
      // 无 Timer，dispose 收回干净。
      logCollector.storageForTesting = _ThrowingExportStorage(
        config: _memoryOnlyConfig,
      );

      await tester.pumpWidget(
        const MaterialApp(home: LogViewerPanel()),
      );
      await _pumpFirstFrame(tester);

      await tester.tap(find.byKey(const Key('log_viewer_export_button')));
      await tester.pump();

      expect(find.text('导出失败'), findsOneWidget);
      expect(find.text('暂无日志可导出'), findsNothing);

      await logCollector.dispose();
    });
  });
}

/// 导出即抛错的存储（经 `storageForTesting` 缝注入触发面板异常分支；
/// 不触文件系统，形态同 log_collector_wave_b_test 的 `_SpyStorage`）。
class _ThrowingExportStorage extends LogStorage {
  _ThrowingExportStorage({required super.config});

  @override
  Future<File?> export({
    DateTime? startTime,
    DateTime? endTime,
    LogLevel? level,
    String? tag,
  }) async {
    throw Exception('storage export failed (test stub)');
  }
}
