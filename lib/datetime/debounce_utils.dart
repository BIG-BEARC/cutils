// Dart imports:
import 'dart:async';

/// * @Author: chuxiong
/// * @Created at: 2026/11/25

/// DebounceUtils —— 防抖节流工具（防连点门 + 输入防抖，双件）。
///
/// - [canRun] 防连点门（throttle，**前沿触发**）：本次可执行则返回 true
///   并锁定 `duration` 冷却窗口；窗口内同 key 后续调用返回 false；
///   窗口到期自动解锁。适合按钮防连点（首点立即生效）。
/// - [debounce] 输入防抖（debounce，**尾沿触发**）：静默满 `duration` 才
///   执行最后一次传入的回调；窗口内重复调用重置计时。
///   适合搜索框输入（停手才执行）。
///
/// 实现为 Timer-map：状态即 [Timer]（到期自移除），无时间戳常驻表、
/// 无容量清扫；不同 key 互不影响。key 为**全局命名空间**（同一实例内
/// 跨场景共享），取名建议带场景前缀（如 `'login-submit'`）防互斥。
///
/// 防抖与节流**状态相互独立**（各自一张 Timer 表）：[canRun] 的冷却不挡
/// 同 key 的 [debounce]；[cancel] 是唯一同时清除两者的入口（该 key 的
/// 待执行防抖 ＋ 防连点冷却一并清除）。
///
/// 依赖：无第三方（仅 SDK dart:async，纯 Dart——测试可经 fakeAsync
/// 确定性推进）。
class DebounceUtils {
  final Map<String, Timer> _throttleTimers = {}; // 冷却中（前沿锁窗）
  final Map<String, Timer> _debounceTimers = {}; // 待执行（尾沿重置）

  /// 防连点门（throttle，前沿触发）——询问即锁窗。
  ///
  /// 本次调用可执行则返回 true，并同时锁定 [duration] 冷却窗口；
  /// 窗口内同 key 后续调用返回 false；窗口到期自动解锁，下次调用重新
  /// 放行（新窗口自放行那次调用起算，被拒调用不续窗）。
  /// 默认 1000ms（对齐 Blankj AndroidUtilCode DebouncingUtils 的
  /// `DEBOUNCING_DEFAULT_VALUE = 1000`，2026-11-25 核实）。
  ///
  /// [duration] 为 Duration.zero 时同步第二次仍会被挡一轮（Timer 下个
  /// 事件循环轮次才移除锁），零时长无实用意义。
  ///
  /// 抛 [ArgumentError]：[key] 经 trim 后为空（含纯空白 key），或
  /// [duration] 为负。trim 仅用于判空，key 不做归一化（`' login '` 与
  /// `'login'` 是两个 key）。
  bool canRun(String key,
      {Duration duration = const Duration(milliseconds: 1000)}) {
    _checkArgs(key, duration);
    if (_throttleTimers.containsKey(key)) return false;
    _throttleTimers[key] = Timer(duration, () => _throttleTimers.remove(key));
    return true;
  }

  /// 输入防抖（debounce，尾沿触发）。
  ///
  /// 静默满 [duration] 才执行**最后一次传入的** [callback]；窗口内重复
  /// 调用重置计时（以最后一次为准）。默认 500ms（社区惯例）。
  ///
  /// 回调在 Timer 中执行：若回调抛错，异常按未捕获异步异常传播
  /// （调用方自负），且该 key 状态已自清、后续调用不受影响；
  /// 页面销毁前待执行的防抖建议先 [cancel]。
  ///
  /// 抛 [ArgumentError]：[key] 经 trim 后为空（含纯空白 key），或
  /// [duration] 为负。trim 仅用于判空，key 不做归一化。
  void debounce(
    String key,
    void Function() callback, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    _checkArgs(key, duration);
    _debounceTimers.remove(key)?.cancel();
    _debounceTimers[key] = Timer(duration, () {
      _debounceTimers.remove(key);
      callback();
    });
  }

  /// 清除该 key 的全部限制状态（待执行防抖 ＋ 防连点冷却），立即可再触发。
  /// 对不存在的 key 无害。
  void cancel(String key) {
    _throttleTimers.remove(key)?.cancel();
    _debounceTimers.remove(key)?.cancel();
  }

  /// 清空全部状态（取消所有待执行 Timer）；登出 / 测试隔离用。
  /// 对空状态无害。
  ///
  /// widget 测试中触发过锁窗 / 防抖的，用例结束前调 [clear]（或把时间
  /// 推过窗口），否则残留 Timer 会导致 flutter_test 的「Timer 仍活跃」
  /// 断言失败。
  void clear() {
    for (final timer in _throttleTimers.values) {
      timer.cancel();
    }
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _throttleTimers.clear();
    _debounceTimers.clear();
  }

  /// 参数校验（两主方法同规）：key 经 trim 后为空抛错（含纯空白 key）；
  /// duration 为负抛错。
  void _checkArgs(String key, Duration duration) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'key 不能为空白（trim 后为空）');
    }
    if (duration < Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'duration 不能为负');
    }
  }
}

/// 顶层单例（与 spUtil / netUtil 同族命名）；页面自建作用域实例亦可用
/// `DebounceUtils()`（全局 key 命名空间仅限单例，局部实例互不干扰）。
final DebounceUtils debounceUtil = DebounceUtils();
