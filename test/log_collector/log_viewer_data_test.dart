// Task 4 — 数据装配层：`loadViewerLogs` 拉取 `getAllLogs()`（内存 + 文件
// 合并；0.6.0 起存储层按 LogEntry.seq 去重），按稳定键
// （timestamp|level|tag|message|source，保留首现）二次去重，再走时间窗
// （>= 含边界）与级别阈值（>= 含边界）两级过滤，最后按
// timestamp 升序返回（面板显示时自行倒序）。
//
// Strict TDD：本文件先于实现落盘，按简报 Step 2 预期 FAIL（`loadViewerLogs`
// 未定义）后再实现 `lib/log_collector/view/log_viewer_data.dart` 转绿。
//
// 文件存储用例（①）沿 `test/file/file_utils_test.dart` 的
// MockPathProviderPlatform 模式打桩 PathProvider；去重等待按主控裁决——
// LogCollector 未暴露 flushForTesting，改用短 flushInterval + 实际延迟等
// 周期 flush 落盘。

// Dart imports:
import 'dart:io';

// Flutter imports:
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/log_collector_config.dart';
import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/view/log_viewer_data.dart';

/// Mock 平台 PathProvider（沿 file_utils_test 既有模式）。
class MockPathProviderPlatform extends Mock
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {}

/// 泵零延迟宏任务直到队列清空（同 wave 测试的确定性排空模式）。
Future<void> _drainCollector() async {
  for (var i = 0; i < 200 && logCollector.pendingLogCount > 0; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  // 队列清空时最后一条的 store 仍在 flight，补几轮宏任务确保落内存。
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mockPlatform = MockPathProviderPlatform();

  // 设置平台
  PathProviderPlatform.instance = mockPlatform;

  // 专用子目录而非 systemTemp 根：隔离宿主机残留文件（同 file_utils_test）。
  final String tempPath =
      '${Directory.systemTemp.path}/cutils_log_viewer_data_test_${DateTime.now().microsecondsSinceEpoch}';
  final Directory tempDir = Directory(tempPath)..createSync(recursive: true);

  setUpAll(() {
    registerFallbackValue(Directory(tempPath));
    // Mock 各平台目录返回
    when(() => mockPlatform.getTemporaryPath())
        .thenAnswer((_) async => tempDir.path);
    when(() => mockPlatform.getApplicationDocumentsPath())
        .thenAnswer((_) async => tempDir.path);
    when(() => mockPlatform.getApplicationSupportPath())
        .thenAnswer((_) async => tempDir.path);
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('loadViewerLogs', () {
    setUp(() async => logCollector.dispose());
    tearDown(() async => logCollector.dispose());

    test('① 去重：内存+文件合并后每条恰好一次（稳定键保留首现）', () async {
      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: true,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
          // 主控裁决：无 flushForTesting 可用——缩短周期 flush 间隔，
          // 用实际延迟等文件 sink 缓冲落盘后再断言。
          flushInterval: Duration(milliseconds: 50),
        ),
      );

      await logCollector.collect(
        LogEntry(level: LogLevel.info, message: 'dedup-a'),
      );
      await logCollector.collect(
        LogEntry(level: LogLevel.warning, message: 'dedup-b'),
      );
      await logCollector.collect(
        LogEntry(level: LogLevel.error, message: 'dedup-c'),
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));

      // 前置自检：getAllLogs 存储层已按 seq 去重（0.6.0 批1 修复），
      // 应为 3 而非修复前的内存 3 + 文件 3 = 6。
      final raw = await logCollector.getAllLogs();
      expect(raw.length, 3, reason: '前置：存储层 seq 去重后每条恰好一次');

      final logs = await loadViewerLogs();
      expect(logs.length, 3, reason: '同一条日志在内存与文件各一份，须去重');
      // 稳定键唯一性：五元组键无重复。
      final keys = logs
          .map((e) =>
              '${e.timestamp.millisecondsSinceEpoch}|${e.level.name}|${e.tag}|${e.message}|${e.source.name}')
          .toSet();
      expect(keys.length, 3);
      expect(
        logs.map((e) => e.message).toSet(),
        {'dedup-a', 'dedup-b', 'dedup-c'},
      );
    });

    test('② 阈值 >=：minLevel 过滤保留 level.index >= minLevel.index（含边界）', () async {
      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: false,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
          // 存储侧不预滤 verbose，过滤职责留给 loadViewerLogs 验证。
          minLevel: LogLevel.verbose,
        ),
      );

      await logCollector.collect(
        LogEntry(level: LogLevel.verbose, message: 'v'),
      );
      await logCollector.collect(
        LogEntry(level: LogLevel.debug, message: 'd'),
      );
      await logCollector.collect(
        LogEntry(level: LogLevel.info, message: 'i'),
      );
      await logCollector.collect(
        LogEntry(level: LogLevel.warning, message: 'w'),
      );
      await _drainCollector();

      // 简报计数锚点：「恰 2 条（info 以下被滤）」对应阈值 info——
      // verbose/debug 被滤，info/warning 保留（info 本身是边界，证明 >= 非 >）。
      final infoUp = await loadViewerLogs(minLevel: LogLevel.info);
      expect(infoUp.length, 2, reason: 'info 以下被滤，info 边界本身保留');
      expect(infoUp.map((e) => e.message), ['i', 'w']);

      // 简报字面阈值 warning：4 条种子中仅 warning 存活。
      final warningUp = await loadViewerLogs(minLevel: LogLevel.warning);
      expect(warningUp.length, 1);
      expect(warningUp.single.message, 'w');
    });

    test('③ 时间窗：windowStart 过滤保留 timestamp >= windowStart', () async {
      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: false,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
          minLevel: LogLevel.verbose,
        ),
      );

      final now = DateTime.now();
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'old-1h',
          timestamp: now.subtract(const Duration(hours: 1)),
        ),
      );
      final recentTs = now.subtract(const Duration(minutes: 5));
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'recent-5min',
          timestamp: recentTs,
        ),
      );
      await _drainCollector();

      final logs = await loadViewerLogs(
          windowStart: now.subtract(const Duration(minutes: 30)));
      expect(logs.length, 1, reason: '30 分钟窗口外（1h 前）被滤');
      expect(logs.single.message, 'recent-5min');

      // 边界：windowStart 恰等于条目时间戳时保留（>= 非 >）。
      final boundary = await loadViewerLogs(windowStart: recentTs);
      expect(boundary.length, 1);
      expect(boundary.single.message, 'recent-5min');
    });

    test('④ 升序：乱序 collect 后按 timestamp 升序返回', () async {
      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: false,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
          minLevel: LogLevel.verbose,
        ),
      );

      final base = DateTime.now();
      // 乱序写入：3 分钟前 → 1 分钟前 → 2 分钟前。
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'm1-3min',
          timestamp: base.subtract(const Duration(minutes: 3)),
        ),
      );
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'm3-1min',
          timestamp: base.subtract(const Duration(minutes: 1)),
        ),
      );
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'm2-2min',
          timestamp: base.subtract(const Duration(minutes: 2)),
        ),
      );
      await _drainCollector();

      final logs = await loadViewerLogs();
      expect(logs.map((e) => e.message), ['m1-3min', 'm2-2min', 'm3-1min']);
      final timestamps = logs.map((e) => e.timestamp).toList();
      final sorted = [...timestamps]..sort((a, b) => a.compareTo(b));
      expect(timestamps, sorted, reason: '返回列表必须 timestamp 升序');
    });

    test('⑤ 稳定键含 source：同五元组缺一（source 不同）两条都保留', () async {
      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: false,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
          minLevel: LogLevel.verbose,
        ),
      );

      final ts = DateTime.now();
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'same',
          tag: 't',
          source: LogSource.custom,
          timestamp: ts,
        ),
      );
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'same',
          tag: 't',
          source: LogSource.debugPrint,
          timestamp: ts,
        ),
      );
      await _drainCollector();

      final logs = await loadViewerLogs();
      expect(logs.length, 2, reason: 'source 参与稳定键：不同来源不互相吞并');
      expect(
        logs.map((e) => e.source).toSet(),
        {LogSource.custom, LogSource.debugPrint},
      );
    });
  });
}
