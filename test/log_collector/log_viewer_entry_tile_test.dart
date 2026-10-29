// Entry tile: `LogViewerEntryTile` renders talker-style colored cards
// (level badge / tag chip / single-line message) and expands on tap to the
// full detail (message / error / monospace stack / extra key-value rows).
//
// Strict TDD: this file was written first against the Task-5 brief and
// observed to FAIL (`LogViewerTheme` / `LogViewerEntryTile` undefined)
// before the implementation landed under lib/log_collector/view/.

// Flutter imports:
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/view/log_viewer_entry_tile.dart';
import 'package:cutils/log_collector/view/log_viewer_theme.dart';

/// 直接 pumpWidget 渲染被测卡片；InkWell 需要 Material 祖先，
/// Text 需要 Directionality，故包 MaterialApp + Scaffold。
Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ---------- S1: error 条目级别徽章（简报 ①） ----------
  group('S1: level badge', () {
    testWidgets('error entry shows ERROR badge with background 0xFFE57373',
        (tester) async {
      final entry = LogEntry(
        level: LogLevel.error,
        message: 'boom',
        tag: 'api',
        timestamp: DateTime(2026, 10, 27, 12, 34, 56, 789),
      );

      await tester.pumpWidget(_wrap(LogViewerEntryTile(entry: entry)));

      expect(find.text('ERROR'), findsOneWidget);

      // 徽章底色断言：经 Key 定位到 Container 的 color 属性
      final badge = tester.widget<Container>(
        find.byKey(const Key('log_viewer_level_badge')),
      );
      expect(badge.color, const Color(0xFFE57373));
    });
  });

  // ---------- S2: 网络卡结构化展示（简报 ②） ----------
  group('S2: network card', () {
    testWidgets(
        'extra with method key renders method badge / url / status / duration',
        (tester) async {
      final entry = LogEntry(
        level: LogLevel.info,
        message: 'GET /api/users -> 200 (128ms)',
        tag: 'network',
        source: LogSource.network,
        timestamp: DateTime(2026, 10, 27, 12, 34, 56, 789),
        extra: const {
          'method': 'GET',
          'url': '/api/users',
          'statusCode': 200,
          'durationMs': 128,
          'requestSummary': null,
          'responseSummary': null,
        },
      );

      await tester.pumpWidget(_wrap(LogViewerEntryTile(entry: entry)));

      // method 徽章替换级别徽章位置；url 占消息位；状态码与耗时附于行尾
      expect(find.text('GET'), findsOneWidget);
      expect(find.text('/api/users'), findsOneWidget);
      expect(find.text('200'), findsOneWidget);
      expect(find.text('128ms'), findsOneWidget);

      // 状态码按 statusColorOf 着色（2xx -> 绿）
      final statusText = tester.widget<Text>(find.text('200'));
      expect(statusText.style?.color, LogViewerTheme.statusColorOf(200));
      expect(statusText.style?.color, const Color(0xFF81C784));
    });
  });

  // ---------- S3: 点击展开 / 收起（简报 ③） ----------
  group('S3: tap to expand / collapse', () {
    testWidgets(
        'stackTrace hidden when collapsed, visible (monospace) when expanded, hidden again after second tap',
        (tester) async {
      final entry = LogEntry(
        level: LogLevel.error,
        message: 'boom',
        tag: 'api',
        timestamp: DateTime(2026, 10, 27, 12, 34, 56, 789),
        stackTrace:
            StackTrace.fromString('#0   main (file:///app/main.dart:5:9)'),
      );

      await tester.pumpWidget(_wrap(LogViewerEntryTile(entry: entry)));

      final stackFinder = find.textContaining('#0   main');

      // 收起态：堆栈不在树上
      expect(stackFinder, findsNothing);

      // 第一次点击展开：堆栈文本可见，且位于等宽字体区
      await tester.tap(find.byType(InkWell));
      await tester.pump();
      expect(stackFinder, findsOneWidget);
      final stackText = tester.widget<Text>(stackFinder);
      expect(stackText.style?.fontFamily, 'monospace');

      // 再次点击收起
      await tester.tap(find.byType(InkWell));
      await tester.pump();
      expect(stackFinder, findsNothing);
    });
  });

  // ---------- S4: 视觉常量纯值断言（简报 ④） ----------
  group('S4: LogViewerTheme pure values', () {
    test('colorOf maps all six levels to spec colors', () {
      expect(LogViewerTheme.colorOf(LogLevel.verbose), const Color(0xFF9E9E9E));
      expect(LogViewerTheme.colorOf(LogLevel.debug), const Color(0xFF64B5F6));
      expect(LogViewerTheme.colorOf(LogLevel.info), const Color(0xFF81C784));
      expect(LogViewerTheme.colorOf(LogLevel.warning), const Color(0xFFFFB74D));
      expect(LogViewerTheme.colorOf(LogLevel.error), const Color(0xFFE57373));
      expect(LogViewerTheme.colorOf(LogLevel.fatal), const Color(0xFFD32F2F));
    });

    test('statusColorOf covers 2xx / 4xx / 5xx / null branches', () {
      expect(LogViewerTheme.statusColorOf(200), const Color(0xFF81C784));
      expect(LogViewerTheme.statusColorOf(404), const Color(0xFFFFB74D));
      expect(LogViewerTheme.statusColorOf(500), const Color(0xFFE57373));
      expect(LogViewerTheme.statusColorOf(null), const Color(0xFF9E9E9E));
    });

    test('panel background is #1E1E1E', () {
      expect(LogViewerTheme.backgroundColor, const Color(0xFF1E1E1E));
    });
  });
}
