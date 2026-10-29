# 通用日志收集模块

> 定位：完整日志采集管线（拦截 → 过滤 → 存储 / 输出）；轻量打点用上层 `log/`（`logger` 薄封装）。
> 依赖：`path_provider`（平台插件，经 `log_storage.dart` 取日志目录）。

## 概述

这是一个通用的日志收集模块，设计目标是在不修改现有项目代码的前提下，通过拦截和监听的方式收集项目中的各种日志。

## 特性

- ✅ **零侵入**：不修改现有代码，通过拦截器自动收集日志
- ✅ **多源收集**：支持debugPrint、异常、文件日志等多种来源
- ✅ **灵活配置**：支持多种配置选项，适应不同环境需求
- ✅ **多种输出**：支持控制台、文件、网络等多种输出方式
- ✅ **高性能**：异步处理、批量输出、内存缓存等优化
- ✅ **易于扩展**：插件化设计，易于添加自定义拦截器和输出器

## 架构设计

```
LogCollector (日志收集器)
├── LogInterceptor (拦截器)
│   ├── DebugPrintInterceptor (debugPrint拦截)
│   ├── ExceptionInterceptor (异常拦截)
│   └── FileLogInterceptor (文件日志监听)
├── LogStorage (存储)
│   ├── MemoryStorage (内存存储)
│   └── FileStorage (文件存储)
└── LogOutput (输出器)
    ├── ConsoleLogOutput (控制台输出)
    ├── FileLogOutput (文件输出，超限自动轮转归档；⚠️ web 平台不可用)
    └── NetworkLogOutput (网络输出，⚠️ 尚未实现——占位类，构造即抛异常)
```

## 快速开始

### 1. 基本使用

```dart
import 'package:cutils/log_collector/log_collector_helper.dart';

// 在main函数中初始化
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 快速初始化（使用默认配置）
  await LogCollectorHelper.quickInitialize();
  
  runApp(MyApp());
}
```

### 2. 手动收集日志

```dart
// 收集不同级别的日志
LogCollectorHelper.debug('这是一条调试日志');
LogCollectorHelper.info('这是一条信息日志');
LogCollectorHelper.warning('这是一条警告日志');
LogCollectorHelper.error('这是一条错误日志', error: e, stackTrace: stackTrace);
LogCollectorHelper.fatal('这是一条致命错误日志', error: e, stackTrace: stackTrace);

// 带额外数据的日志
LogCollectorHelper.log(
  '用户操作日志',
  level: LogLevel.info,
  tag: 'user_action',
  extra: {
    'userId': '12345',
    'action': 'login',
  },
);

// 压制控制台输出：条目照常采集（内存 + 文件，查询 / 导出可查），
// 仅不进控制台类输出器——适合 release 下低值 / 高频日志留档不刷屏。
// 语义边界：不追溯拦截来源已上控制台的原始输出（如 debugPrint）；
// 该标志仅进程内有效，不持久化。六个级别方法均带此参数。
LogCollectorHelper.debug('高频心跳日志', suppressConsole: true);
```

### 3. 高级配置

```dart
import 'package:cutils/log_collector/log_collector.dart';
import 'package:cutils/log_collector/log_collector_config.dart';
import 'package:cutils/log_collector/log_interceptor.dart';
import 'package:cutils/log_collector/log_output.dart';

// 创建自定义配置
final config = LogCollectorConfig(
  minLevel: LogLevel.info, // 最小日志级别
  enableFileStorage: true, // 启用文件存储
  enableMemoryStorage: true, // 启用内存存储
  maxMemoryLogCount: 2000, // 内存最大日志数
  retentionDays: 7, // 日志保留天数
  filterTags: ['network', 'database'], // 只收集特定标签的日志
);

// 创建输出器
//
// ⚠️ NetworkLogOutput 当前为占位类（尚未实现），直接构造会抛
// UnimplementedError——请勿使用，待后续版本实现。
// FileLogOutput 将日志逐行写入文件，超 maxFileSize 自动轮转归档、超
// maxFileCount 删最旧（行为对齐 LogStorage 文件面；无周期 flush，进程
// 异常终止可能丢尾部缓冲日志）。注意：引入
// dart:io 后整个 log_output.dart（含 ConsoleLogOutput/BatchLogOutput）
// 在 web 平台不可用。
final outputs = [
  ConsoleLogOutput(enableColor: true),
  FileLogOutput(
    filePath: '/path/to/logs/app.log', // 父目录不存在时自动创建
    maxFileSize: 10 * 1024 * 1024, // 10MB，超出轮转
    maxFileCount: 10, // 活跃文件 + 归档合计上限
  ),
  // BatchLogOutput(                                   // 批量输出，提高性能
  //   delegate: NetworkLogOutput(endpoint: 'https://api.example.com/logs'),
  //   batchSize: 100,
  // ),                                                 // 尚未实现，占位
];

// 创建拦截器
final interceptors = [
  DebugPrintInterceptor(),
  ExceptionInterceptor(),
];

// 初始化
await LogCollector.instance.initialize(
  config: config,
  outputs: outputs,
  interceptors: interceptors,
);
```

## 配置说明

### LogCollectorConfig

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| minLevel | LogLevel | LogLevel.debug | 最小日志级别 |
| storagePath | String? | null | 日志存储路径（null使用默认路径） |
| maxFileSize | int | 10MB | 单个日志文件最大大小 |
| maxFileCount | int | 10 | 最大日志文件数量 |
| retentionDays | int | 7 | 日志保留天数 |
| enableFileStorage | bool | true | 是否启用文件存储 |
| enableMemoryStorage | bool | true | 是否启用内存存储 |
| maxMemoryLogCount | int | 1000 | 内存中最大日志数量 |
| filterTags | List<String> | [] | 过滤的标签列表（空列表表示不过滤） |
| enableCompression | bool | false | 是否启用日志压缩 |
| autoCleanExpiredLogs | bool | true | 是否自动清理过期日志 |

### 预设配置

```dart
// 开发环境配置
final devConfig = LogCollectorConfig.development();

// 生产环境配置
final prodConfig = LogCollectorConfig.production();
```

## 日志级别

- `LogLevel.verbose` - 详细日志
- `LogLevel.debug` - 调试日志
- `LogLevel.info` - 信息日志
- `LogLevel.warning` - 警告日志
- `LogLevel.error` - 错误日志
- `LogLevel.fatal` - 致命错误

## 日志来源

- `LogSource.debugPrint` - Flutter debugPrint
- `LogSource.console` - 控制台输出
- `LogSource.file` - 文件日志
- `LogSource.exception` - 异常日志
- `LogSource.network` - 网络日志
- `LogSource.custom` - 自定义日志
- `LogSource.route` - 路由日志（`RouteLogObserver` 路由打点）

## 查询和导出日志

```dart
final collector = LogCollector.instance;

// 查询日志
final logs = await collector.getAllLogs(
  startTime: DateTime.now().subtract(Duration(days: 1)),
  endTime: DateTime.now(),
  level: LogLevel.error,
  tag: 'network',
);

// 导出日志
final exportFile = await collector.exportLogs(
  startTime: DateTime.now().subtract(Duration(days: 7)),
  level: LogLevel.warning,
);

if (exportFile != null) {
  print('日志已导出到: ${exportFile.path}');
}

// 清空日志
await collector.clearLogs();
```

## 日志查看器

可选的运行时日志查看器（悬浮球 + 全屏面板），**默认关闭**——宿主不调用
`attachViewer` 即无球、无桥接输出器，运行时行为零变化；显式 attach 才启用。
面板只读 + 导出（搜索 / 级别阈值 / 时间窗过滤，不提供清空入口）。相关符号
（`attachViewer` / `LogViewerController` / `loadViewerLogs` / `ViewerBridgeOutput` /
`LogViewerPanel` / `LogViewerEntryTile` / `LogViewerTheme` / `RouteLogObserver`）
均经 `log_collector_export.dart` 统一导出。

### 1. 最小接入（attachViewer）

```dart
import 'package:cutils/log_collector/log_collector_export.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LogCollectorHelper.quickInitialize();
  runApp(MaterialApp(navigatorKey: navigatorKey /* ... */));
  attachViewer(navigatorKey: navigatorKey);
}
```

- **宿主必须配 `navigatorKey`**（挂到运行中的 Navigator，如
  `MaterialApp.navigatorKey`）——悬浮球与面板路由都经它定位根 Navigator。
- `runApp` 前后调用均可：首帧前调用安全，内部逐帧等根 Overlay 就绪后再挂球。
- 卸载用 `LogViewerController.detach()`（移除球与桥接输出器，可再次 attach）。

### 2. 网络打点契约（LogCollectorHelper.network）

统一网络日志打点，供查看器按结构化字段过滤：

```dart
static Future<void> network({
  required String method, // 请求方法
  required String url, // 请求地址
  int? statusCode, // 状态码（null = 请求失败）
  int? durationMs, // 耗时毫秒
  String? requestSummary, // 请求摘要
  String? responseSummary, // 响应摘要
  LogLevel? level, // 显式级别优先；缺省按 statusCode 推导
  String tag = 'network',
  Object? error,
  StackTrace? stackTrace,
});
```

`extra` 恒含六键（缺省参数以 null 值键保留）：

| 键 | 类型 | 说明 |
|------|------|------|
| method | String | 请求方法 |
| url | String | 请求地址 |
| statusCode | int? | 状态码 |
| durationMs | int? | 耗时毫秒 |
| requestSummary | String? | 请求摘要 |
| responseSummary | String? | 响应摘要 |

未显式传 `level` 时按 `statusCode` 推导：

| statusCode | 推导级别 |
|------------|----------|
| null（请求失败） | error |
| >= 500 | error |
| 400 - 499 | warning |
| 其余 | info |

### 3. 路由打点（RouteLogObserver）

原生 Navigator 直接挂 `observers:`：

```dart
MaterialApp(
  navigatorObservers: [RouteLogObserver()],
  /* ... */
)
```

push / pop / replace / remove 四类事件记为 `LogSource.route`
（`tag: 'route'`、`level: info`）；查看器面板自身的路由事件不打点（自指忽略）。
go_router / auto_route：机制兼容预期（NavigatorObserver 为 Flutter 原生接口）——未实测。

### 4. 原生日志上报（协议位预留）

native 侧日志（Android `Log.d` / iOS `NSLog` 等）自动采集——机制上 Dart 层
拿不到；仅预留 EventChannel 上报协议位，本期不实现。

## 自定义拦截器

```dart
class CustomInterceptor extends LogInterceptor {
  @override
  Future<void> onStart() async {
    // 启动时的操作，例如监听某个事件
  }

  @override
  Future<void> onStop() async {
    // 停止时的操作，例如取消监听
  }
}

// 使用自定义拦截器
collector.addInterceptor(CustomInterceptor());
```

## 自定义输出器

```dart
class CustomOutput extends LogOutput {
  @override
  Future<void> output(LogEntry entry) async {
    // 自定义输出逻辑，例如发送到第三方服务
  }
}

// 使用自定义输出器
collector.addOutput(CustomOutput());
```

> **isConsole 契约**：若自定义输出器向控制台写入（developer.log /
> debugPrint / print），必须 override `isConsole` 为 `true`；包装 /
> 委托型输出器必须转发 `delegate.isConsole`（参考 `BatchLogOutput`）。
> 否则 `LogEntry.suppressConsole` 的条目级压制对本输出器不生效。

## 注意事项

1. **初始化时机**：建议在`main`函数中，`WidgetsFlutterBinding.ensureInitialized()`之后初始化
2. **性能考虑**：大量日志可能影响性能，建议在生产环境提高`minLevel`
3. **存储空间**：注意日志文件可能占用较多存储空间，合理设置`retentionDays`
4. **异常处理**：异常拦截器会捕获所有未处理的异常，确保不影响应用正常运行

## 最佳实践

1. **开发环境**：使用`LogCollectorConfig.development()`，启用所有拦截器
2. **生产环境**：使用`LogCollectorConfig.production()`，只收集警告和错误日志
3. **网络输出**：使用`BatchLogOutput`包装网络输出器，减少网络请求
4. **标签分类**：使用有意义的标签对日志进行分类，便于后续查询和分析

## 示例

完整示例请参考 `example/` 目录。
