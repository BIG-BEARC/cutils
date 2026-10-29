// Viewer bridge: `ViewerBridgeOutput` re-broadcasts every dispatched entry
// (including `suppressConsole` ones, because it stays a non-console output)
// on a broadcast stream, and closes that stream on dispose.
//
// Strict TDD: this file was written first against the Task-3 brief and
// observed to FAIL (`ViewerBridgeOutput` undefined) before the implementation
// landed under `lib/log_collector/view/`.
//
// Broadcast streams do not replay past events: subscriptions are established
// BEFORE `collect`, otherwise entries dispatched earlier would be missed.

// Dart imports:
import 'dart:async';

// Flutter imports:
import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/log_collector_config.dart';
import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/view/viewer_bridge_output.dart';

/// Pumps zero-delay macrotasks until [predicate] holds, so dispatch drains
/// deterministically without real wall-clock delays (same pattern as the
/// existing wave tests).
Future<void> _pumpUntil(bool Function() predicate) async {
  for (var i = 0; i < 200 && !predicate(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ViewerBridgeOutput', () {
    setUp(() async => logCollector.dispose());
    tearDown(() async => logCollector.dispose());

    test('bridged entries (incl. suppressConsole) reach every listener',
        () async {
      final bridge = ViewerBridgeOutput();
      // 广播流不缓存事件——订阅必须先于 collect 建立。
      final first = <LogEntry>[];
      final second = <LogEntry>[];
      final sub1 = bridge.stream.listen(first.add);
      final sub2 = bridge.stream.listen(second.add);

      await logCollector.initialize(
        config: const LogCollectorConfig(
          enableFileStorage: false,
          enableMemoryStorage: true,
          autoCleanExpiredLogs: false,
        ),
      );
      logCollector.addOutput(bridge);

      await logCollector.collect(LogEntry(level: LogLevel.info, message: 'a'));
      await logCollector.collect(
        LogEntry(
          level: LogLevel.info,
          message: 'b',
          suppressConsole: true,
        ),
      );
      await _pumpUntil(() => first.length == 2 && second.length == 2);

      // isConsole 保持默认 false：分发层只跳过控制台类输出器，
      // suppressConsole 条目仍照常桥接进面板（两个订阅者各收两条）。
      expect(bridge.isConsole, isFalse);
      expect(first.map((e) => e.message), ['a', 'b']);
      expect(second.map((e) => e.message), ['a', 'b']);

      await sub1.cancel();
      await sub2.cancel();
    });

    test('dispose closes the stream (onDone fires)', () async {
      final bridge = ViewerBridgeOutput();
      final done = Completer<void>();
      final sub = bridge.stream.listen((_) {}, onDone: done.complete);

      await bridge.dispose();

      expect(done.isCompleted, isTrue);
      await sub.cancel();
    });
  });
}
