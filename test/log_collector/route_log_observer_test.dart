// Route logging: `RouteLogObserver` turns NavigatorObserver callbacks into
// `LogSource.route` entries and skips the viewer's own panel route.
//
// Strict TDD: this file was written first against the Task-2 brief and
// observed to FAIL (`RouteLogObserver` undefined / `LogSource.route` missing)
// before the implementation landed under `lib/log_collector/`.
//
// No real Navigator is needed: MaterialPageRoute instances are constructed
// directly and the observer callbacks are invoked by hand; a sink injected
// via `onEntry` records the emitted entries.

// Flutter imports:
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/route_log_observer.dart';

/// 构造命名路由（builder 不会被真正调用，仅占位）。
MaterialPageRoute<void> _namedRoute(String name) {
  return MaterialPageRoute<void>(
    settings: RouteSettings(name: name),
    builder: (_) => const SizedBox.shrink(),
  );
}

/// 构造匿名路由（settings.name == null）。
MaterialPageRoute<void> _anonymousRoute() {
  return MaterialPageRoute<void>(
    builder: (_) => const SizedBox.shrink(),
  );
}

/// 注入录制台：经 `onEntry` 收录观察器产出的每一条条目。
class _Rig {
  final List<LogEntry> received = <LogEntry>[];

  late final RouteLogObserver observer = RouteLogObserver(
    onEntry: (entry) async => received.add(entry),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ---------- S1: didPush 基本契约（简报 ①） ----------
  group('S1: didPush named route', () {
    test('emits one entry: source route / tag route / level info / message',
        () {
      final rig = _Rig();
      rig.observer.didPush(_namedRoute('/home'), null);

      final entry = rig.received.single;
      expect(entry.source, LogSource.route);
      expect(entry.tag, 'route');
      expect(entry.level, LogLevel.info);
      expect(entry.message, 'push: /home');
    });
  });

  // ---------- S2: pop / replace / remove 文案（简报 ②） ----------
  group('S2: pop / replace / remove messages', () {
    test('didPop -> "pop: /home"', () {
      final rig = _Rig();
      rig.observer.didPop(_namedRoute('/home'), null);
      expect(rig.received.single.message, 'pop: /home');
    });

    test('didReplace(/a -> /b) -> "replace: /a -> /b" (old first)', () {
      final rig = _Rig();
      rig.observer.didReplace(
        newRoute: _namedRoute('/b'),
        oldRoute: _namedRoute('/a'),
      );
      expect(rig.received.single.message, 'replace: /a -> /b');
    });

    test('didRemove -> "remove: /home"', () {
      final rig = _Rig();
      rig.observer.didRemove(_namedRoute('/home'), null);
      expect(rig.received.single.message, 'remove: /home');
    });
  });

  // ---------- S3: 匿名路由回退 runtimeType（简报 ③） ----------
  group('S3: anonymous routes fall back to runtimeType', () {
    test('didPush anonymous route -> message contains route.runtimeType', () {
      final rig = _Rig();
      final route = _anonymousRoute();
      rig.observer.didPush(route, null);
      expect(
        rig.received.single.message,
        'push: ${route.runtimeType.toString()}',
      );
    });

    test('didPop anonymous route -> same fallback', () {
      final rig = _Rig();
      rig.observer.didPop(_anonymousRoute(), null);
      expect(rig.received.single.message, contains('MaterialPageRoute'));
    });
  });

  // ---------- S4: 面板路由自指忽略（简报 ④） ----------
  group('S4: viewer panel route self-reference is ignored', () {
    test('panelRouteName is the fixed viewer route name', () {
      expect(RouteLogObserver.panelRouteName, 'cutils_log_viewer');
    });

    test('didPush of the panel route emits nothing', () {
      final rig = _Rig();
      rig.observer.didPush(
        _namedRoute(RouteLogObserver.panelRouteName),
        null,
      );
      expect(rig.received, isEmpty);
    });

    test('didPop of the panel route emits nothing', () {
      final rig = _Rig();
      rig.observer.didPop(_namedRoute(RouteLogObserver.panelRouteName), null);
      expect(rig.received, isEmpty);
    });

    test('didReplace with panel route on the old side emits nothing', () {
      final rig = _Rig();
      rig.observer.didReplace(
        newRoute: _namedRoute('/b'),
        oldRoute: _namedRoute(RouteLogObserver.panelRouteName),
      );
      expect(rig.received, isEmpty);
    });

    test('didReplace with panel route on the new side emits nothing', () {
      final rig = _Rig();
      rig.observer.didReplace(
        newRoute: _namedRoute(RouteLogObserver.panelRouteName),
        oldRoute: _namedRoute('/a'),
      );
      expect(rig.received, isEmpty);
    });

    test('didRemove of the panel route emits nothing', () {
      final rig = _Rig();
      rig.observer.didRemove(
        _namedRoute(RouteLogObserver.panelRouteName),
        null,
      );
      expect(rig.received, isEmpty);
    });

    test(
        'didPush only checks the new route: pushing below the panel still logs',
        () {
      final rig = _Rig();
      rig.observer.didPush(
        _namedRoute('/home'),
        _namedRoute(RouteLogObserver.panelRouteName),
      );
      expect(rig.received.single.message, 'push: /home');
    });
  });

  // ---------- S5: onEntry 注入生效（简报 ⑤，默认路径由 example 验收覆盖） ----------
  group('S5: onEntry injection', () {
    test('injected sink receives every emitted entry', () {
      final rig = _Rig();
      rig.observer.didPush(_namedRoute('/a'), null);
      rig.observer.didPop(_namedRoute('/a'), null);
      expect(rig.received.map((e) => e.message), ['push: /a', 'pop: /a']);
    });
  });
}
