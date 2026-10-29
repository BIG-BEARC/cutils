// `LogCollectorHelper.network()` unified network logging contract.
//
// Strict TDD: written against the task-1 brief first and observed to FAIL
// (no `network` method on the helper) before the minimal additive
// implementation landed in `lib/log_collector/log_collector_helper.dart`.

import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/log_collector_helper.dart';
import 'package:cutils/log_collector/log_entry.dart';

/// extra 恒定六键（含 null 值键）——网络打点契约的钉定集合。
const Set<String> sixExtraKeys = {
  'method',
  'url',
  'statusCode',
  'durationMs',
  'requestSummary',
  'responseSummary',
};

/// Pumps zero-delay macrotasks until [count] network-sourced entries show up
/// in memory storage, so dispatch drains deterministically without real
/// wall-clock delays (same pattern as the existing wave tests).
Future<List<LogEntry>> _pumpNetworkEntries(int count) async {
  for (var i = 0; i < 200; i++) {
    final logs = await logCollector.getAllLogs();
    final networkLogs =
        logs.where((e) => e.source == LogSource.network).toList();
    if (networkLogs.length >= count) {
      return networkLogs;
    }
    await Future<void>.delayed(Duration.zero);
  }
  fail('Timed out waiting for $count network entries to be dispatched.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await logCollector.dispose();
    await LogCollectorHelper.quickInitialize(
      minLevel: LogLevel.verbose,
      enableFileStorage: false,
    );
  });
  tearDown(() async => logCollector.dispose());

  // ---------- ① 200 全参 ----------
  group('① full-param 200 entry', () {
    test('message, level, source, tag, extra and error fields', () async {
      final stackTrace = StackTrace.current;
      final error = Exception('boom');
      await LogCollectorHelper.network(
        method: 'GET',
        url: 'https://a.b/x',
        statusCode: 200,
        durationMs: 128,
        requestSummary: 'req-body',
        responseSummary: 'resp-body',
        error: error,
        stackTrace: stackTrace,
      );
      final entry = (await _pumpNetworkEntries(1)).single;
      final extra = entry.extra!;

      expect(entry.message, 'GET https://a.b/x -> 200 (128ms)');
      expect(entry.level, LogLevel.info);
      expect(entry.source, LogSource.network);
      expect(entry.tag, 'network');
      expect(extra.keys.toSet(), sixExtraKeys);
      expect(extra['method'], 'GET');
      expect(extra['url'], 'https://a.b/x');
      expect(extra['statusCode'], 200);
      expect(extra['durationMs'], 128);
      expect(extra['requestSummary'], 'req-body');
      expect(extra['responseSummary'], 'resp-body');
      // error / stackTrace 原样落到 LogEntry 同名字段
      expect(entry.error, same(error));
      expect(entry.stackTrace, same(stackTrace));
      expect(entry.suppressConsole, isFalse);
    });
  });

  // ---------- ② 级别推导 ----------
  group('② level derivation from statusCode', () {
    test(
        '404 -> warning; 500 -> error; null -> error; 2xx/3xx -> info; '
        'null durationMs omits the timing segment', () async {
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/404', statusCode: 404);
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/500', statusCode: 500);
      await LogCollectorHelper.network(method: 'GET', url: 'https://a.b/null');
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/201', statusCode: 201);
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/302', statusCode: 302);
      final entries = await _pumpNetworkEntries(5);

      LogEntry byUrl(String url) =>
          entries.singleWhere((e) => e.extra!['url'] == url);
      expect(byUrl('https://a.b/404').level, LogLevel.warning);
      expect(byUrl('https://a.b/500').level, LogLevel.error);
      expect(byUrl('https://a.b/null').level, LogLevel.error);
      expect(byUrl('https://a.b/201').level, LogLevel.info);
      expect(byUrl('https://a.b/302').level, LogLevel.info);
      // durationMs 为 null 时省略耗时段
      expect(byUrl('https://a.b/404').message, 'GET https://a.b/404 -> 404');
    });

    test('minimal call keeps all six extra keys with null values', () async {
      await LogCollectorHelper.network(method: 'GET', url: 'https://a.b/min');
      final entry = (await _pumpNetworkEntries(1)).single;
      final extra = entry.extra!;

      expect(extra.keys.toSet(), sixExtraKeys);
      expect(extra['statusCode'], isNull);
      expect(extra['durationMs'], isNull);
      expect(extra['requestSummary'], isNull);
      expect(extra['responseSummary'], isNull);
    });
  });

  // ---------- ③ 显式 level 覆盖 ----------
  group('③ explicit level override', () {
    test('statusCode 200 + level: error -> entry level == error', () async {
      await LogCollectorHelper.network(
        method: 'GET',
        url: 'https://a.b/ovr',
        statusCode: 200,
        level: LogLevel.error,
      );
      final entry = (await _pumpNetworkEntries(1)).single;
      expect(entry.level, LogLevel.error);
    });
  });

  // ---------- ④ tag ----------
  group('④ tag', () {
    test("custom tag is passed through; default is 'network'", () async {
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/t1', statusCode: 200, tag: 'api');
      await LogCollectorHelper.network(
          method: 'GET', url: 'https://a.b/t2', statusCode: 200);
      final entries = await _pumpNetworkEntries(2);

      final custom =
          entries.firstWhere((e) => e.extra!['url'] == 'https://a.b/t1');
      final defaultTag =
          entries.firstWhere((e) => e.extra!['url'] == 'https://a.b/t2');
      expect(custom.tag, 'api');
      expect(defaultTag.tag, 'network');
    });
  });

  // ---------- ⑤ FAILED 无状态码 ----------
  group('⑤ FAILED without statusCode', () {
    test('long error.toString() is truncated to 120 chars', () async {
      final longError = 'SocketException: ${'x' * 200}';
      expect(longError.length, greaterThan(120)); // 前置：确实超长
      await LogCollectorHelper.network(
        method: 'POST',
        url: 'https://a.b/y',
        error: longError,
      );
      final entry = (await _pumpNetworkEntries(1)).single;

      expect(
        entry.message,
        'POST https://a.b/y -> FAILED (${longError.substring(0, 120)})',
      );
      expect(entry.level, LogLevel.error);
      // LogEntry.error 字段保留原始对象（不截断），仅消息内截断
      expect(entry.error, same(longError));
    });

    test('short error stays untruncated', () async {
      await LogCollectorHelper.network(
        method: 'POST',
        url: 'https://a.b/s',
        error: 'timeout',
      );
      final entry = (await _pumpNetworkEntries(1)).single;
      expect(entry.message, 'POST https://a.b/s -> FAILED (timeout)');
    });

    test('null error yields bare FAILED message', () async {
      await LogCollectorHelper.network(method: 'POST', url: 'https://a.b/y');
      final entry = (await _pumpNetworkEntries(1)).single;
      expect(entry.message, 'POST https://a.b/y -> FAILED');
    });
  });

  // ---------- ⑥ JSON round-trip ----------
  group('⑥ JSON round-trip', () {
    test('extra keeps all six keys (null-valued keys survive)', () async {
      await LogCollectorHelper.network(
        method: 'GET',
        url: 'https://a.b/rt',
        statusCode: 200,
        durationMs: 42,
      );
      final entry = (await _pumpNetworkEntries(1)).single;

      final restored = LogEntry.fromJson(entry.toJson());
      final extra = restored.extra!;
      expect(extra.keys.toSet(), sixExtraKeys);
      expect(extra['method'], 'GET');
      expect(extra['url'], 'https://a.b/rt');
      expect(extra['statusCode'], 200);
      expect(extra['durationMs'], 42);
      expect(extra['requestSummary'], isNull);
      expect(extra['responseSummary'], isNull);
    });
  });
}
