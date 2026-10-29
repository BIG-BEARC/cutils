// Dart imports:
import 'dart:async';

import '../log_entry.dart';
import '../log_output.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志查看器桥接输出器：把分发到的条目以广播流喂给查看器面板

/// 日志查看器桥接输出器：挂在 [LogCollector] 的输出器列表上，把每条分发到
/// 本输出器的 [LogEntry] 原样投到广播流 [stream]，供查看器面板订阅实时刷新。
///
/// `isConsole` 刻意**不 override**（保持基类默认 `false`）——分发层只对
/// `isConsole == true` 的输出器跳过 `suppressConsole` 条目，桥接输出器因此
/// 对全部条目（含压制控制台的条目）照常广播，面板与存储看到同一份完整流水。
///
/// 广播流不缓存历史事件：订阅必须先于日志产生；晚到的订阅者只收此后的新
/// 条目（历史条目走存储查询，不靠流回放）。
class ViewerBridgeOutput extends LogOutput {
  final StreamController<LogEntry> _controller =
      StreamController<LogEntry>.broadcast();

  /// 桥接广播流：查看器面板订阅此流即可实时拿到所有分发条目。
  ///
  /// 可多订阅（broadcast）；[dispose] 后该流完成（onDone 触发）。
  Stream<LogEntry> get stream => _controller.stream;

  @override
  Future<void> output(LogEntry entry) async {
    // 只入队不等待消费者（broadcast 控制器无背压）：慢订阅者不阻塞
    // collector 的分发队列。
    _controller.add(entry);
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}
