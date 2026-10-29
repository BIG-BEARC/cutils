// Dart imports:
import 'dart:async';

// Flutter imports:
import 'package:flutter/widgets.dart';

import 'log_collector.dart';
import 'log_entry.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 路由打点观察器：把 Navigator 路由事件采集为 route 来源日志

/// 路由打点观察器：挂在 `MaterialApp.navigatorObservers` 上，把
/// didPush / didPop / didReplace / didRemove 四类路由事件转成 [LogEntry]
/// （`source: LogSource.route`、`tag: 'route'`、`level: LogLevel.info`）交给
/// [onEntry]（默认走顶层单例 `logCollector.collect`，进完整采集管线）。
///
/// 文案契约：命名路由显示 `settings.name`，匿名路由（name 为 null）回退
/// `runtimeType`（如 `MaterialPageRoute`）；四种事件分别打点为
/// `push: /home` / `pop: /home` / `replace: /a -> /b`（旧在前）/ `remove: /home`。
///
/// 自指忽略：事件涉事路由的 `settings.name` 等于 [panelRouteName] 即整条
/// 跳过——防日志查看器面板自身的导航被记录成查看器日志（自指回路）。
class RouteLogObserver extends NavigatorObserver {
  /// 构造观察器。
  ///
  /// [onEntry] 为空时默认走 `logCollector.collect`（条目进内存 / 文件存储 +
  /// 输出器分发）；测试 / 桥接场景可注入自定义 sink 录制。
  RouteLogObserver({Future<void> Function(LogEntry entry)? onEntry})
      : _onEntry = onEntry ?? logCollector.collect;

  /// 日志查看器面板的路由名——该路由上的导航事件不打点（自指忽略）。
  static const String panelRouteName = 'cutils_log_viewer';

  final Future<void> Function(LogEntry entry) _onEntry;

  /// 路由推入：只打新路由（[previousRoute] 不参与——面板之下继续导航仍正常打点）。
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPanelRoute(route)) {
      return;
    }
    _emit('push: ${_routeLabel(route)}');
  }

  /// 路由弹出：打被 pop 的路由。
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPanelRoute(route)) {
      return;
    }
    _emit('pop: ${_routeLabel(route)}');
  }

  /// 路由替换：新旧任一路由是面板即整条跳过；文案旧路由在前（`/a -> /b`）。
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (_isPanelRoute(newRoute) || _isPanelRoute(oldRoute)) {
      return;
    }
    _emit('replace: ${_routeLabel(oldRoute)} -> ${_routeLabel(newRoute)}');
  }

  /// 路由移除：打被 remove 的路由。
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPanelRoute(route)) {
      return;
    }
    _emit('remove: ${_routeLabel(route)}');
  }

  /// 路由标签：命名路由用 `settings.name`，匿名路由回退 `runtimeType`
  /// （spec：匿名路由显示 runtimeType）。
  String _routeLabel(Route<dynamic>? route) =>
      route?.settings.name ?? route.runtimeType.toString();

  /// 是否为查看器面板自身路由（匿名路由 name 为 null，恒不等）。
  bool _isPanelRoute(Route<dynamic>? route) =>
      route?.settings.name == panelRouteName;

  /// 构造并投递一条 route 打点条目。
  ///
  /// NavigatorObserver 回调是同步 `void`，无法等待投递完成——`unawaited`
  /// 显式声明放行（fire-and-forget），异常由 collector 管线自兜底。
  void _emit(String message) {
    unawaited(
      _onEntry(
        LogEntry(
          level: LogLevel.info,
          message: message,
          tag: 'route',
          source: LogSource.route,
        ),
      ),
    );
  }
}
