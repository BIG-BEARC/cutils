// Dart imports:
import 'dart:async';

// Package imports:
import 'package:cutils/cutils.dart';
import 'package:dio/dio.dart';

// Flutter imports:
import 'package:flutter/material.dart';

// Project imports:
import '../network_log_dio_adapter.dart';
import 'demo_base.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 网络日志演示：dio 拦截器打点 + 悬浮球查看

/// 网络日志演示：三个按钮分别触发 成功 / 404 / 连接失败 三类请求，统一经
/// 带 [NetworkLogDioAdapter] 的 Dio 实例发出，打点落到 [LogCollectorHelper]
/// 管线——拖出悬浮球（bug 图标）即可在日志面板里看到对应网络条目。
class NetworkLogDemo extends StatefulWidget {
  const NetworkLogDemo({super.key});

  @override
  State<NetworkLogDemo> createState() => _NetworkLogDemoState();
}

class _NetworkLogDemoState extends State<NetworkLogDemo> {
  /// 共享 Dio 实例：三个按钮统一走它（拦截器只挂一次）。
  final Dio _dio = Dio(
    BaseOptions(
      // 无效 host 的 DNS 解析在不同平台耗时差异大，钳一个上界避免久等。
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  )..interceptors.add(NetworkLogDioAdapter());

  /// 最近一次请求结果文案（页面下方展示）。
  String _lastResult = '（暂无请求，点上方按钮）';

  bool _loading = false;

  /// 发起 GET 并更新结果文案：2xx 走返回值，非 2xx（如 404）与连接失败
  /// 都以 [DioException] 抛出，按有无 response 区分文案。
  Future<void> _send(String label, String url) async {
    setState(() {
      _loading = true;
      _lastResult = '$label 请求中…';
    });
    try {
      final response = await _dio.get<dynamic>(url);
      if (!mounted) return;
      setState(() {
        _lastResult = '$label -> HTTP ${response.statusCode} 成功';
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _lastResult = e.response != null
            ? '$label -> HTTP ${e.response!.statusCode}（非 2xx，走 onError 打点）'
            : '$label -> 连接失败（${e.type.name}，走 onError 打点）';
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _lastResult = '$label -> 异常：$e';
      });
    }
  }

  @override
  void dispose() {
    _dio.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DemoScaffold(
      title: '网络日志',
      children: [
        const DemoRow(
          title: 'dio 打点适配器',
          expr: 'Dio(..)..interceptors.add(NetworkLogDioAdapter())',
          result: '请求自动经 LogCollectorHelper.network 打点，'
              '拖动悬浮球（bug 图标）打开日志面板查看 method/url/状态码/耗时',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton(
              onPressed: _loading
                  ? null
                  : () => unawaited(
                        _send('成功', 'https://httpbin.org/get'),
                      ),
              child: const Text('成功（GET /get）'),
            ),
            ElevatedButton(
              onPressed: _loading
                  ? null
                  : () => unawaited(
                        _send('404', 'https://httpbin.org/status/404'),
                      ),
              child: const Text('404（/status/404）'),
            ),
            ElevatedButton(
              onPressed: _loading
                  ? null
                  : () => unawaited(
                        _send('连接失败', 'https://cutils-demo.invalid/get'),
                      ),
              child: const Text('连接失败（无效 host）'),
            ),
          ],
        ),
        Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_lastResult),
            ),
          ),
        ),
      ],
    );
  }
}
