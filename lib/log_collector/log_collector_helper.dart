import 'log_collector.dart';
import 'log_collector_config.dart';
import 'log_entry.dart';
import 'log_interceptor.dart';
import 'log_output.dart';

/// * @Author: chuxiong
/// * @Created at: 2025/01/XX
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志收集器辅助类，提供便捷的初始化和使用方式

class LogCollectorHelper {
  static LogCollector? _instance;

  /// 获取日志收集器实例
  static LogCollector get instance {
    final inst = _instance ??= LogCollector();
    return inst;
  }

  /// 快速初始化（使用默认配置）
  static Future<void> quickInitialize({
    LogLevel minLevel = LogLevel.debug,
    bool enableFileStorage = true,
    bool enableMemoryStorage = true,
    bool enableConsoleOutput = true,
    bool enableDebugPrintInterceptor = true,
    bool enableExceptionInterceptor = true,
  }) async {
    final config = LogCollectorConfig(
      minLevel: minLevel,
      enableFileStorage: enableFileStorage,
      enableMemoryStorage: enableMemoryStorage,
    );

    final outputs = <LogOutput>[];
    if (enableConsoleOutput) {
      outputs.add(ConsoleLogOutput());
    }

    final interceptors = <LogInterceptor>[];
    if (enableDebugPrintInterceptor) {
      interceptors.add(DebugPrintInterceptor());
    }
    if (enableExceptionInterceptor) {
      interceptors.add(ExceptionInterceptor());
    }

    await instance.initialize(
      config: config,
      outputs: outputs,
      interceptors: interceptors,
    );
  }

  /// 手动收集日志
  ///
  /// [suppressConsole] 语义见 [LogEntry.suppressConsole]（本类各级别方法的
  /// 同名参数均透传它）。
  static Future<void> log(
    String message, {
    LogLevel level = LogLevel.info,
    String tag = 'manual',
    Map<String, dynamic>? extra,
    bool suppressConsole = false,
  }) async {
    await instance.collect(LogEntry(
      level: level,
      message: message,
      tag: tag,
      source: LogSource.custom,
      extra: extra,
      suppressConsole: suppressConsole,
    ));
  }

  /// 收集调试日志
  static Future<void> debug(
    String message, {
    String tag = 'debug',
    bool suppressConsole = false,
  }) async {
    await log(message,
        level: LogLevel.debug, tag: tag, suppressConsole: suppressConsole);
  }

  /// 收集信息日志
  static Future<void> info(
    String message, {
    String tag = 'info',
    bool suppressConsole = false,
  }) async {
    await log(message,
        level: LogLevel.info, tag: tag, suppressConsole: suppressConsole);
  }

  /// 收集警告日志
  static Future<void> warning(
    String message, {
    String tag = 'warning',
    bool suppressConsole = false,
  }) async {
    await log(message,
        level: LogLevel.warning, tag: tag, suppressConsole: suppressConsole);
  }

  /// 收集错误日志
  static Future<void> error(
    String message, {
    String tag = 'error',
    Object? error,
    StackTrace? stackTrace,
    bool suppressConsole = false,
  }) async {
    await instance.collect(LogEntry(
      level: LogLevel.error,
      message: message,
      tag: tag,
      source: LogSource.custom,
      error: error,
      stackTrace: stackTrace,
      suppressConsole: suppressConsole,
    ));
  }

  /// 收集致命错误日志
  static Future<void> fatal(
    String message, {
    String tag = 'fatal',
    Object? error,
    StackTrace? stackTrace,
    bool suppressConsole = false,
  }) async {
    await instance.collect(LogEntry(
      level: LogLevel.fatal,
      message: message,
      tag: tag,
      source: LogSource.custom,
      error: error,
      stackTrace: stackTrace,
      suppressConsole: suppressConsole,
    ));
  }

  /// 收集网络请求日志（统一网络打点）
  ///
  /// 消息格式（钉死契约，供日志查看器等下游解析）：
  /// - 有状态码：`METHOD url -> code`，有耗时段时追加 ` (Nms)`；
  /// - 无状态码：`METHOD url -> FAILED`，有错误对象时追加
  ///   ` (错误串超 120 字符时截断到 120)`。
  ///
  /// 级别：显式 [level] 优先；否则按 [statusCode] 推导
  /// （null→error；>=500→error；400-499→warning；其余→info）。
  ///
  /// [extra] 恒含六键 `method / url / statusCode / durationMs /
  /// requestSummary / responseSummary`（缺省参数以 null 值键保留），
  /// 便于查看器按结构化字段过滤。
  static Future<void> network({
    required String method,
    required String url,
    int? statusCode,
    int? durationMs,
    String? requestSummary,
    String? responseSummary,
    LogLevel? level,
    String tag = 'network',
    Object? error,
    StackTrace? stackTrace,
  }) async {
    await instance.collect(LogEntry(
      level: level ?? _levelFromStatusCode(statusCode),
      message: _networkMessage(method, url, statusCode, durationMs, error),
      tag: tag,
      source: LogSource.network,
      error: error,
      stackTrace: stackTrace,
      extra: {
        'method': method,
        'url': url,
        'statusCode': statusCode,
        'durationMs': durationMs,
        'requestSummary': requestSummary,
        'responseSummary': responseSummary,
      },
      suppressConsole: false,
    ));
  }

  /// 网络打点消息格式（见 [network] 的钉定契约）。
  static String _networkMessage(
    String method,
    String url,
    int? statusCode,
    int? durationMs,
    Object? error,
  ) {
    if (statusCode != null) {
      // durationMs 为 null 时省略耗时段
      return durationMs != null
          ? '$method $url -> $statusCode (${durationMs}ms)'
          : '$method $url -> $statusCode';
    }
    return error != null
        ? '$method $url -> FAILED (${_truncate(error.toString(), 120)})'
        : '$method $url -> FAILED';
  }

  /// 按状态码推导日志级别：null→error；>=500→error；400-499→warning；其余→info。
  static LogLevel _levelFromStatusCode(int? statusCode) {
    if (statusCode == null || statusCode >= 500) {
      return LogLevel.error;
    }
    if (statusCode >= 400) {
      return LogLevel.warning;
    }
    return LogLevel.info;
  }

  /// 超长字符串截断到 [maxLength] 字符（不超过则原样返回）。
  static String _truncate(String s, int maxLength) {
    return s.length > maxLength ? s.substring(0, maxLength) : s;
  }
}
