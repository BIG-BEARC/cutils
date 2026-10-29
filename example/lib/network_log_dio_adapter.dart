// Dart imports:
import 'dart:async';

// Package imports:
import 'package:cutils/cutils.dart';
import 'package:dio/dio.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description dio 网络打点适配器：请求 / 响应 / 异常统一转 LogCollectorHelper.network

/// dio 网络日志适配器：挂进 `Dio.interceptors` 后，所有经该实例发出的请求
/// 都会经 [LogCollectorHelper.network] 打点（进完整采集管线，悬浮球 / 面板
/// 可见），宿主可直接抄走。
///
/// - [onRequest]：在 `options.extra['cu_stopwatch']` 存入 [Stopwatch] 计时，
///   并预生成请求摘要（headers 之外的关键信息，120 字符截断）；
/// - [onResponse]：带状态码 + 耗时打点（级别由 network() 按状态码推导）；
/// - [onError]：404 / 连接失败等走这里——有响应时带状态码，无响应时带
///   异常对象（`err.error`，缺失回退 `err.message`）与堆栈。
///
/// 注意：dio 默认 `validateStatus` 只放行 2xx，非 2xx（如 404）不进
/// [onResponse] 而是进 [onError]（`err.response` 非空），状态码照样记录。
class NetworkLogDioAdapter extends Interceptor {
  /// 计时器在 [RequestOptions.extra] 中的键（简报钉定值）。
  static const String stopwatchExtraKey = 'cu_stopwatch';

  /// 请求摘要在 [RequestOptions.extra] 中的键（适配器内部使用）。
  static const String _requestSummaryExtraKey = 'cu_request_summary';

  /// 摘要截断长度（复用 network 打点的 120 字符惯例）。
  static const int _summaryMaxLength = 120;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[stopwatchExtraKey] = Stopwatch()..start();
    options.extra[_requestSummaryExtraKey] = _buildRequestSummary(options);
    handler.next(options);
  }

  @override
  void onResponse(
      Response<dynamic> response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    unawaited(
      LogCollectorHelper.network(
        method: options.method,
        url: options.uri.toString(),
        statusCode: response.statusCode,
        durationMs: _elapsedMs(options),
        requestSummary: _requestSummaryOf(options),
        responseSummary: _buildResponseSummary(response),
      ),
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    unawaited(
      LogCollectorHelper.network(
        method: options.method,
        url: options.uri.toString(),
        statusCode: err.response?.statusCode,
        durationMs: _elapsedMs(options),
        requestSummary: _requestSummaryOf(options),
        error: err.error ?? err.message,
        stackTrace: err.stackTrace,
      ),
    );
    handler.next(err);
  }

  /// 取走并停止计时器，返回累计毫秒数（无计时器时返回 null）。
  int? _elapsedMs(RequestOptions options) {
    final stopwatch = options.extra[stopwatchExtraKey];
    if (stopwatch is! Stopwatch) {
      return null;
    }
    if (stopwatch.isRunning) {
      stopwatch.stop();
    }
    return stopwatch.elapsedMilliseconds;
  }

  /// 读取 onRequest 阶段预生成的请求摘要。
  String? _requestSummaryOf(RequestOptions options) {
    final summary = options.extra[_requestSummaryExtraKey];
    return summary is String ? summary : null;
  }

  /// 请求摘要：method + url + 请求体片段（headers 之外的关键信息，截断）。
  String _buildRequestSummary(RequestOptions options) {
    final buffer = StringBuffer('${options.method} ${options.uri}');
    final data = options.data;
    if (data != null) {
      buffer.write(' | body: ${_truncate(data.toString())}');
    }
    return _truncate(buffer.toString());
  }

  /// 响应摘要：statusMessage + 响应体片段（截断）。
  String? _buildResponseSummary(Response<dynamic> response) {
    final message = response.statusMessage;
    final data = response.data;
    final body = data == null ? null : _truncate(data.toString());
    if (message == null || message.isEmpty) {
      return body;
    }
    return body == null ? message : '$message | body: $body';
  }

  /// 超长字符串截断到 [_summaryMaxLength] 字符（不超过则原样返回）。
  String _truncate(String s) {
    return s.length > _summaryMaxLength ? s.substring(0, _summaryMaxLength) : s;
  }
}
