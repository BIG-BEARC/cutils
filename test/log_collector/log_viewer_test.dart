// Task 7 — 悬浮球 + `LogViewerController` + `attachViewer`：Overlay 挂载（首帧
// 前 attach 逐帧重试，上限 300 帧 r2-#13）、showBall / hideBall、detach 后可
// 重新 attach、点击球 push 面板路由（`RouteLogObserver.panelRouteName`）且球
// 隐藏、面板 pop 后球复现。
//
// Strict TDD：本文件先于实现落盘，按简报 Step 2 预期 FAIL（`log_viewer.dart`
// 的 `LogViewerController` / `attachViewer` 未定义）后再实现转绿。
//
// 树语境：球以 OverlayEntry 插入 MaterialApp navigator 的根 Overlay——
// pumpWidget(MaterialApp(navigatorKey: key)) 提供 overlay / navigator 语境；
// attach 在测试体内（帧间）调用，插入后需 `tester.pump()` 推进一帧才可见。
// 收尾统一 detach（静态控制器状态跨用例留存，必须清干净）+ dispose 收集器。

// Flutter imports:
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/route_log_observer.dart';
import 'package:cutils/log_collector/view/log_viewer.dart';
import 'package:cutils/log_collector/view/log_viewer_panel.dart';

/// 录制 didPush 路由名的观察器（⑤ 捕获面板路由的 RouteSettings.name 用）。
class _RecordingObserver extends NavigatorObserver {
  final List<String?> pushedNames = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedNames.add(route.settings.name);
  }
}

/// 惯例树：MaterialApp + navigatorKey + Scaffold（home 占位）。
Widget _hostApp(GlobalKey<NavigatorState> key,
    {List<NavigatorObserver>? observers}) {
  return MaterialApp(
    navigatorKey: key,
    navigatorObservers: observers ?? const <NavigatorObserver>[],
    home: const Scaffold(),
  );
}

void main() {
  // 简报钉定的球 Key（测试可见常量）。
  const ballKey = Key('cutils_log_viewer_ball');

  testWidgets('① attach 后球出现（Overlay 内），stream 非空', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_hostApp(key));

    expect(find.byKey(ballKey), findsNothing, reason: 'attach 前无球');
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();

    expect(find.byKey(ballKey), findsOneWidget,
        reason: 'attach 后球出现在根 Overlay');
    expect(LogViewerController.stream, isNotNull, reason: '桥接流随 attach 就绪');
  });

  testWidgets('② hideBall 消失 / showBall 复现', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_hostApp(key));
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget);

    LogViewerController.hideBall();
    await tester.pump();
    expect(find.byKey(ballKey), findsNothing, reason: 'hideBall 后球消失');

    LogViewerController.showBall();
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget, reason: 'showBall 后球复现');
  });

  testWidgets('③ drag 后吸最近左边（onPanUpdate 跟手 / onPanEnd 吸边）', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_hostApp(key));
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();

    // 默认停靠右边；大幅左拖（跨中点 400）后松手 → 吸到左边缘 margin 处。
    await tester.drag(find.byKey(ballKey), const Offset(-500, 40));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byKey(ballKey)).dx, 8.0,
        reason: '松手后吸到左边（margin 8）');
  });

  testWidgets('④ detach 后球消失且可重新 attach，stream 复位', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_hostApp(key));
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget);

    LogViewerController.detach();
    await tester.pump();
    expect(find.byKey(ballKey), findsNothing, reason: 'detach 后球消失');
    expect(LogViewerController.stream, isNull, reason: '桥接流随 detach 关闭');

    // 可重新 attach（新桥接 + 球复现）。
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget, reason: '重新 attach 后球复现');
    expect(LogViewerController.stream, isNotNull);
  });

  testWidgets('⑤ 首帧前 attach（attachViewer 先于 pumpWidget）两帧内球出现，不抛错',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    // r2-#13 时序：attachViewer 时 currentState 仍为 null → 逐帧重试等 Overlay。
    attachViewer(navigatorKey: key);
    await tester.pumpWidget(_hostApp(key));

    await tester.pump();
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget, reason: '两帧内球出现，不丢球');
  });

  testWidgets('⑥ 点击球 push 面板路由（panelRouteName）且球隐藏，pop 后球复现', (tester) async {
    final key = GlobalKey<NavigatorState>();
    final observer = _RecordingObserver();
    await tester
        .pumpWidget(_hostApp(key, observers: <NavigatorObserver>[observer]));
    LogViewerController.attach(navigatorKey: key);
    await tester.pump();
    expect(find.byKey(ballKey), findsOneWidget);

    await tester.tap(find.byKey(ballKey));
    await tester.pump();
    expect(find.byKey(ballKey), findsNothing, reason: 'push 前 hideBall——球隐藏');

    await tester.pumpAndSettle();
    expect(observer.pushedNames, contains(RouteLogObserver.panelRouteName),
        reason: '面板以 panelRouteName 路由推入');
    expect(find.byType(LogViewerPanel), findsOneWidget, reason: '面板页已打开');

    // 面板 pop → push future 完成 → showBall 复现。
    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(ballKey), findsOneWidget, reason: '面板关闭后球复现');
  });

  testWidgets('⑦ Overlay 300 帧未就绪：debugPrint 提示后放弃（不抛错不静默）', (tester) async {
    final orphanKey = GlobalKey<NavigatorState>();
    final messages = <String>[];
    final originalPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) {
        messages.add(message);
      }
    };
    try {
      // orphanKey 永不挂树 → currentState 恒 null → 重试至上限后放弃。
      LogViewerController.attach(navigatorKey: orphanKey);
      await tester.pumpWidget(_hostApp(GlobalKey<NavigatorState>()));
      for (var i = 0; i < 310; i++) {
        await tester.pump();
      }

      expect(
        messages.any((m) => m.contains('LogViewerController')),
        isTrue,
        reason: '放弃时有 debugPrint 日志，不静默',
      );

      // 放弃后控制器仍可用：换正确的 key 重新 attach 正常挂球。
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(_hostApp(key));
      LogViewerController.attach(navigatorKey: key);
      await tester.pump();
      expect(find.byKey(ballKey), findsOneWidget, reason: '放弃后重新 attach 正常');
    } finally {
      debugPrint = originalPrint;
    }
  });

  tearDown(() async {
    // 静态控制器状态跨用例留存——每例收尾 detach 清球 + 清桥接；随后 dispose
    // 收集器兜底（清 outputs 列表）。
    LogViewerController.detach();
    await logCollector.dispose();
  });
}
