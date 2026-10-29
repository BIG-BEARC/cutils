/// * @Author: chuxiong
/// * @Created at: 2025/01/XX
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志收集模块导出文件
///
/// 定位：完整日志采集管线（拦截 → 过滤 → 存储 / 输出）；轻量打点用 `log/`。
/// 依赖：`path_provider`（平台插件——经 log_storage.dart 取日志目录，测试需打桩）。
///
/// 使用方式：
/// ```dart
/// import 'package:cutils/log_collector/log_collector_export.dart';
/// ```
library;

// 核心类
export 'log_collector.dart';
export 'log_entry.dart';
export 'log_collector_config.dart';

// 拦截器
export 'log_interceptor.dart';

// 输出器
export 'log_output.dart';

// 存储
export 'log_storage.dart';

// 辅助类
export 'log_collector_helper.dart';

// 查看器
export 'route_log_observer.dart';
export 'view/log_viewer.dart';
export 'view/log_viewer_data.dart';
export 'view/log_viewer_panel.dart';
export 'view/log_viewer_entry_tile.dart';
export 'view/log_viewer_theme.dart';
export 'view/viewer_bridge_output.dart';
