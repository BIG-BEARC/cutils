/// * @Author: chuxiong
/// * @Created at: 2025/01/XX
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志条目
library;

/// 日志级别（按严重度递增，索引用于 [LogCollectorConfig.minLevel] 过滤）。
enum LogLevel {
  /// 详细日志（最低级别，开发期排查）。
  verbose, // 详细日志

  /// 调试日志。
  debug, // 调试日志

  /// 信息日志。
  info, // 信息日志

  /// 警告日志。
  warning, // 警告日志

  /// 错误日志。
  error, // 错误日志

  /// 致命错误（最高级别）。
  fatal, // 致命错误
}

/// 日志来源，标识条目由哪个拦截器 / 通道产生。
enum LogSource {
  /// 来自 Flutter `debugPrint`。
  debugPrint, // Flutter debugPrint

  /// 控制台输出。
  console, // 控制台输出

  /// 文件日志。
  file, // 文件日志

  /// 异常日志（[FlutterError] / Dart zone）。
  exception, // 异常日志

  /// 网络日志。
  network, // 网络日志

  /// 自定义日志（业务方手动收集）。
  custom, // 自定义日志

  /// 路由日志（`RouteLogObserver` 路由打点）。
  route, // 路由日志
}

/// 日志条目
class LogEntry {
  /// 日志级别
  final LogLevel level;

  /// 日志内容
  final String message;

  /// 日志标签/分类
  final String tag;

  /// 日志来源
  final LogSource source;

  /// 时间戳
  final DateTime timestamp;

  /// 堆栈跟踪
  final StackTrace? stackTrace;

  /// 错误对象
  final Object? error;

  /// 额外数据
  final Map<String, dynamic>? extra;

  /// 线程ID（如果有）
  final String? threadId;

  /// 压制控制台输出：为 `true` 时本条目照常进入采集管线（内存 + 文件存储，
  /// getLogs / export 可查），仅在分发环节跳过控制台类输出器（见
  /// [LogOutput.isConsole]）。
  ///
  /// 语义边界：
  /// - 只拦 collector 的控制台类输出器分发；不追溯拦截条目来源已产生的输出
  ///   （如 debugPrint 原始打印在拦截器收集前就已上控制台）。
  /// - 仅进程内分发路由有效，不持久化：不进 [toJson] / [fromJson]，文件读回
  ///   的条目该标志恒为 `false`（若未来做日志回灌 / 重放需注意会重新上控制台）。
  final bool suppressConsole;

  /// 自增序号，由 [LogCollector.collect] 在入队时分配，外部无需设置。
  ///
  /// 用于 [LogStorage.getLogs] 合并内存与文件结果时去重：同一条目先落文件、
  /// 又驻留内存会各出现一次，按 [seq] 命中内存集合的文件条目跳过。
  /// `0` 表示未分配（旧版本落盘的文件条目、或业务方手工构造的条目），
  /// 不参与去重、照常保留。跨会话通过微秒时间戳基址避免撞号。
  int seq;

  LogEntry({
    required this.level,
    required this.message,
    this.tag = 'default',
    this.source = LogSource.custom,
    DateTime? timestamp,
    this.stackTrace,
    this.error,
    Map<String, dynamic>? extra,
    this.threadId,
    this.suppressConsole = false,
    this.seq = 0,
  })  : extra = extra == null ? null : Map<String, dynamic>.unmodifiable(extra),
        timestamp = timestamp ?? DateTime.now();

  /// 转换为字符串
  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.write('[${timestamp.toIso8601String()}]');
    buffer.write('[$level]');
    buffer.write('[$tag]');
    buffer.write('[$source]');
    if (threadId != null) {
      buffer.write('[$threadId]');
    }
    buffer.write(' $message');
    if (error != null) {
      buffer.write('\nError: $error');
    }
    if (stackTrace != null) {
      buffer.write('\nStackTrace: $stackTrace');
    }
    final extraMap = extra;
    if (extraMap != null && extraMap.isNotEmpty) {
      buffer.write('\nExtra: $extraMap');
    }
    return buffer.toString();
  }

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'level': level.name,
      'message': message,
      'tag': tag,
      'source': source.name,
      'timestamp': timestamp.toIso8601String(),
      'stackTrace': stackTrace?.toString(),
      'error': error?.toString(),
      'extra': extra,
      'threadId': threadId,
      'seq': seq,
    };
  }

  /// 从JSON创建
  factory LogEntry.fromJson(Map<String, dynamic> json) {
    return LogEntry(
      level: LogLevel.values.firstWhere(
        (e) => e.name == json['level'],
        orElse: () => LogLevel.info,
      ),
      message: json['message'] as String? ?? '',
      tag: json['tag'] as String? ?? 'default',
      source: LogSource.values.firstWhere(
        (e) => e.name == json['source'],
        orElse: () => LogSource.custom,
      ),
      timestamp: DateTime.parse(json['timestamp'] as String),
      stackTrace: (json['stackTrace'] as String?) != null
          ? StackTrace.fromString(json['stackTrace'] as String)
          : null,
      error: json['error'],
      extra: json['extra'] != null
          ? Map<String, dynamic>.unmodifiable(
              Map<String, dynamic>.from(json['extra'] as Map),
            )
          : null,
      threadId: json['threadId'] as String?,
      // 旧版本落盘的文件无 seq 字段，读回为 0（不参与去重）。
      seq: json['seq'] as int? ?? 0,
    );
  }
}
