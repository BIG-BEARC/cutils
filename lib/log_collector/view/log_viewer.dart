// Dart imports:
import 'dart:async';
import 'dart:math' as math;

// Flutter imports:
import 'package:flutter/material.dart';

import '../log_collector.dart';
import '../log_entry.dart';
import '../route_log_observer.dart';
import 'log_viewer_panel.dart';
import 'viewer_bridge_output.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志查看器挂载入口：悬浮球（拖拽 / 吸边 / 点击开面板）+ 控制器

/// 挂载日志查看器悬浮球：[LogViewerController.attach] 的顶层入口。
///
/// ```dart
/// void main() {
///   final navigatorKey = GlobalKey<NavigatorState>();
///   runApp(MaterialApp(navigatorKey: navigatorKey, ...));
///   attachViewer(navigatorKey: navigatorKey);
/// }
/// ```
///
/// 首帧前调用也安全——内部逐帧等根 Overlay 就绪（见 [LogViewerController.attach]）。
/// 不调用即无球、无桥接输出器，运行时行为零变化。
void attachViewer({required GlobalKey<NavigatorState> navigatorKey}) =>
    LogViewerController.attach(navigatorKey: navigatorKey);

/// 日志查看器控制器：attach 挂球 / detach 卸球，showBall / hideBall 控制球
/// 可见性，[stream] 暴露桥接广播流（面板路由注入用）。
///
/// 生命周期：[attach] 创建共享 [ViewerBridgeOutput] 并 `addOutput` 注册进
/// 顶层单例 [logCollector]（此后全部分发条目实时广播）；[detach] 移除球与
/// 桥接输出器并关闭桥接流（关闭后 collector 不再向其分发）。球以
/// [OverlayEntry] 插入 `navigatorKey` 对应 Navigator 的根 Overlay——面板
/// 打开期间 [hideBall]（置顶的球会压在路由之上，属体验项）。
///
/// 全静态实现（工具定位，进程内单球）；不构造实例。
class LogViewerController {
  LogViewerController._();

  /// 测试可见的悬浮球 Key（`cutils_log_viewer_ball`）。
  static const Key ballKey = Key('cutils_log_viewer_ball');

  /// attach 逐帧重试上限（r2-#13：首帧前 currentState 为 null，等 Overlay
  /// 就绪；超限 debugPrint 提示后放弃，不抛错、不静默）。
  static const int _maxAttachRetries = 300;

  /// attach 传入的 navigator key（球 / 面板路由都经它找 Navigator）。
  static GlobalKey<NavigatorState>? _navigatorKey;

  /// 共享桥接输出器（attach 创建，detach 移除 + 关闭）。
  static ViewerBridgeOutput? _bridge;

  /// 是否处于 attach 态（detach 后为 false）。
  static bool _isAttached = false;

  /// 当前挂着的球条目（null = 球未上屏）。
  static OverlayEntry? _ballEntry;

  /// attach 代际号：detach / 重挂自增，使在途重试回调全部失效。
  static int _attachGeneration = 0;

  /// 挂载悬浮球：创建桥接输出器注册进 [logCollector]，等根 Overlay 就绪后
  /// 把球插入 Overlay。
  ///
  /// 时序（r2-#13）：`runApp` 前后调用均可——`currentState == null` 时经
  /// addPostFrameCallback 逐帧重试（上限 [_maxAttachRetries] 帧），就绪即
  /// 挂球；超限 debugPrint 提示并放弃。放弃后仍处于 attach 态——同 key
  /// 再次 attach 命中幂等跳过、不会重新重试，需先 [detach] 再 attach 才会
  /// 重试挂载。重复 attach：同 key 幂等；换 key 等价 detach 后重挂。
  static void attach({required GlobalKey<NavigatorState> navigatorKey}) {
    if (_isAttached && identical(_navigatorKey, navigatorKey)) {
      return; // 同 key 重复 attach：幂等。
    }
    if (_isAttached) {
      detach(); // 换 key 重挂：先卸旧球与旧桥接。
    }
    _attachGeneration++;
    _navigatorKey = navigatorKey;
    _bridge = ViewerBridgeOutput();
    logCollector.addOutput(_bridge!);
    _isAttached = true;
    _mountBallWhenReady(_attachGeneration);
  }

  /// 卸载悬浮球与桥接输出器：球从 Overlay 移除，桥接流关闭，[stream] 复位
  /// 为 null。可再次 [attach]。
  static void detach() {
    _attachGeneration++; // 在途重试回调全部失效。
    _isAttached = false;
    hideBall();
    final bridge = _bridge;
    _bridge = null;
    _navigatorKey = null;
    if (bridge != null) {
      // 先移出分发列表再关闭：此后 collector 不再向已关闭的桥接 add 条目。
      logCollector.removeOutput(bridge);
      unawaited(bridge.dispose());
    }
  }

  /// 显示悬浮球（attach 态下；球已在屏则幂等）。未 attach / Overlay 未就绪
  /// 时为安全 no-op。
  static void showBall() {
    if (!_isAttached || _ballEntry != null) {
      return;
    }
    _insertBall();
  }

  /// 隐藏悬浮球（球不在屏则幂等）。面板打开期间用它隐藏球。
  static void hideBall() {
    final entry = _ballEntry;
    _ballEntry = null;
    if (entry == null) {
      return;
    }
    entry.remove();
    entry.dispose();
  }

  /// 桥接广播流：attach 态非 null，面板路由注入用
  /// （`LogViewerPanel.liveUpdates`）；detach 后为 null（旧流已关闭）。
  static Stream<LogEntry>? get stream => _bridge?.stream;

  /// 球挂载：Overlay 已就绪立即插；否则安排下一帧重试。
  static void _mountBallWhenReady(int generation) {
    if (_readyOverlay() != null) {
      _insertBall();
      return;
    }
    _retryNextFrame(generation, 0);
  }

  /// 当前可用的根 Overlay（attach 态 + navigator 就绪）；不可用返回 null。
  static OverlayState? _readyOverlay() {
    if (!_isAttached) {
      return null;
    }
    final overlay = _navigatorKey?.currentState?.overlay;
    if (overlay != null && overlay.mounted) {
      return overlay;
    }
    return null;
  }

  /// 逐帧重试等 Overlay 就绪：每帧末检查一次，就绪即挂球；达上限放弃并
  /// debugPrint 提示（不抛错、不静默）。旧代际回调直接退出。
  ///
  /// `scheduleFrame`：addPostFrameCallback 自身不排帧——空闲树（无动画 /
  /// 无指针事件）下不主动排帧则重试永远等不到下一帧；显式排帧保证「逐帧」
  /// 节奏真实成立。
  static void _retryNextFrame(int generation, int attempt) {
    WidgetsBinding.instance.scheduleFrame();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation != _attachGeneration || !_isAttached) {
        return; // 已 detach / 重挂——本代重试作废。
      }
      if (_readyOverlay() != null) {
        _insertBall();
        return;
      }
      if (attempt + 1 >= _maxAttachRetries) {
        debugPrint(
          'LogViewerController: attach 放弃——$_maxAttachRetries 帧内根 Overlay '
          '未就绪，请确认 navigatorKey 已挂到运行中的 Navigator'
          '（如 MaterialApp.navigatorKey）。',
        );
        return;
      }
      _retryNextFrame(generation, attempt + 1);
    });
  }

  /// 创建球条目并插入根 Overlay（就绪检查 + 防重入）。
  static void _insertBall() {
    final overlay = _readyOverlay();
    final key = _navigatorKey;
    if (overlay == null || key == null || _ballEntry != null) {
      return;
    }
    // 每次上屏新建条目：已 remove 的 OverlayEntry 不允许二次 insert。
    _ballEntry = OverlayEntry(
      builder: (BuildContext context) => _FloatingBall(navigatorKey: key),
    );
    overlay.insert(_ballEntry!);
  }
}

/// 悬浮球：56px 圆形半透明底 + bug 图标；拖拽跟手、松手吸最近左右边、点击
/// push 日志面板（面板关闭后球复现）。
///
/// 位置记忆：停靠位置记录在静态 [_lastTopLeft]，跨 hideBall / showBall 的
/// 条目重建保留（进程内，不持久化）。
class _FloatingBall extends StatefulWidget {
  const _FloatingBall({required this.navigatorKey});

  /// 宿主 navigator key：点击开面板时经它 push。
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<_FloatingBall> createState() => _FloatingBallState();
}

class _FloatingBallState extends State<_FloatingBall> {
  /// 球直径（56px，简报钉定）。
  static const double _ballSize = 56;

  /// 吸边 / 拖拽边界留白。
  static const double _edgeMargin = 8;

  /// 吸边动画时长（拖拽中为零延迟跟手）。
  static const Duration _snapDuration = Duration(milliseconds: 250);

  /// 跨条目重建的停靠位置记忆（默认右边、垂直 60% 处）。
  static Offset? _lastTopLeft;

  /// 当前球左上角位置（首帧 build 内按屏幕尺寸定默认值）。
  Offset? _topLeft;

  /// 最近一次布局拿到的屏幕尺寸（吸边 / 越界钳制用）。
  Size _screenSize = Size.zero;

  /// 是否拖拽中（true 时 AnimatedPositioned 零延迟跟手）。
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _topLeft = _lastTopLeft;
  }

  /// 拖拽跟手：按增量移动并钳制在屏内。
  void _onPanUpdate(DragUpdateDetails details) {
    setState(() {
      _dragging = true;
      _topLeft = _clamp(_topLeft! + details.delta, _screenSize);
      _lastTopLeft = _topLeft;
    });
  }

  /// 松手吸边：球心在中线左半吸左边、右半吸右边（纵向保持不动）。
  void _onPanEnd(DragEndDetails details) {
    setState(() {
      _dragging = false;
      final snapToLeft = _topLeft!.dx + _ballSize / 2 < _screenSize.width / 2;
      final targetLeft = snapToLeft
          ? _edgeMargin
          : _screenSize.width - _ballSize - _edgeMargin;
      _topLeft = _clamp(Offset(targetLeft, _topLeft!.dy), _screenSize);
      _lastTopLeft = _topLeft;
    });
  }

  /// 位置钳制在屏内（margin ~ 屏宽/高 - 球 - margin；max < min 时取 min，
  /// 极小屏下球保持贴左/贴顶不越界）。
  Offset _clamp(Offset candidate, Size screenSize) {
    return Offset(
      _clampToRange(
        candidate.dx,
        _edgeMargin,
        screenSize.width - _ballSize - _edgeMargin,
      ),
      _clampToRange(
        candidate.dy,
        _edgeMargin,
        screenSize.height - _ballSize - _edgeMargin,
      ),
    );
  }

  double _clampToRange(double value, double min, double max) {
    if (max < min) {
      return min;
    }
    return math.min(math.max(value, min), max);
  }

  /// 点击开面板：push 前 hideBall（置顶的球会压在路由之上，体验项），
  /// push future 完成后 showBall 复现。
  void _openPanel() {
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) {
      return;
    }
    LogViewerController.hideBall();
    unawaited(
      navigator
          .push<void>(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              settings: const RouteSettings(
                name: RouteLogObserver.panelRouteName,
              ),
              builder: (BuildContext context) =>
                  LogViewerPanel(liveUpdates: LogViewerController.stream),
            ),
          )
          .then((_) => LogViewerController.showBall()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 屏幕尺寸经 MediaQuery 取（球挂在 MaterialApp 的根 Overlay 下，恒有
    // MediaQuery 祖先；根 Overlay 满屏，与窗口尺寸一致）。不能用
    // LayoutBuilder——它自带 RenderObject，会插在 Overlay theater 与
    // Positioned 之间打断 ParentData 传递。
    final screenSize = MediaQuery.sizeOf(context);
    _screenSize = screenSize;
    final topLeft = _clamp(
      _topLeft ??
          Offset(
            screenSize.width - _ballSize - _edgeMargin,
            screenSize.height * 0.6,
          ),
      screenSize,
    );
    _topLeft = topLeft;
    _lastTopLeft = topLeft;
    // AnimatedPositioned 必须直接作为 theater（Stack 语境）的子树根——中间
    // 不得有 RenderObject 型组件。
    return AnimatedPositioned(
      key: LogViewerController.ballKey,
      duration: _dragging ? Duration.zero : _snapDuration,
      curve: Curves.easeOutCubic,
      left: topLeft.dx,
      top: topLeft.dy,
      width: _ballSize,
      height: _ballSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: _onPanUpdate,
        onPanEnd: _onPanEnd,
        onTap: _openPanel,
        child: Container(
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black54,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black26,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.bug_report,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }
}
