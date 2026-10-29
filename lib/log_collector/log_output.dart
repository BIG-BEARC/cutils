import 'dart:developer' as developer;

// Dart imports:
import 'dart:async';
import 'dart:convert';
import 'dart:io';

// Flutter imports:
import 'package:flutter/foundation.dart';

// Package imports:
import 'package:path/path.dart' as path;

import 'log_entry.dart';

/// * @Author: chuxiong
/// * @Created at: 2025/01/XX
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志输出器接口

/// 日志输出器抽象基类。子类实现 [output] 将一条 [LogEntry] 投递到目标
/// （控制台 / 文件 / 网络）。可选实现 [initialize] / [dispose] 管理资源。
abstract class LogOutput {
  /// 是否为控制台类输出器。
  ///
  /// 声明制契约：凡向控制台写入（developer.log / debugPrint / print）的
  /// 输出器**必须** override 为 `true`，否则 `LogEntry.suppressConsole` 的
  /// 条目级压制对本输出器不生效（分发层只能按此标识跳过，机制上拦不住
  /// 输出器自身向控制台写）。**包装 / 委托型输出器必须转发**
  /// `delegate.isConsole`（参考 [BatchLogOutput]），否则被包装的控制台
  /// 输出器会绕过压制。默认 `false`——文件 / 网络 / 自定义输出器无需关心。
  bool get isConsole => false;

  /// 输出一条日志条目。
  Future<void> output(LogEntry entry);

  /// 初始化输出器（如打开连接 / 文件）。默认空实现。
  Future<void> initialize() async {}

  /// 销毁输出器（如 flush / 关闭流）。默认空实现。
  Future<void> dispose() async {}
}

/// 控制台输出器：通过 `developer.log` 输出（避免被 debugPrint 拦截器再次捕获）。
class ConsoleLogOutput extends LogOutput {
  /// 是否带 ANSI 颜色（按级别着色）。
  final bool enableColor;

  ConsoleLogOutput({this.enableColor = true});

  @override
  bool get isConsole => true;

  @override
  Future<void> output(LogEntry entry) async {
    if (enableColor) {
      _printWithColor(entry);
    } else {
      // 使用 developer.log 而非 print，符合 CLAUDE.md 规范，
      // 且避免被 debugPrint 拦截器再次捕获造成噪音/递归。
      developer.log(entry.toString());
    }
  }

  void _printWithColor(LogEntry entry) {
    // 根据日志级别选择不同的颜色（在支持ANSI颜色的终端）
    final colorCode = _getColorCode(entry.level);
    developer.log('\x1B[${colorCode}m${entry.toString()}\x1B[0m');
  }

  int _getColorCode(LogLevel level) {
    switch (level) {
      case LogLevel.verbose:
        return 90; // 灰色
      case LogLevel.debug:
        return 36; // 青色
      case LogLevel.info:
        return 32; // 绿色
      case LogLevel.warning:
        return 33; // 黄色
      case LogLevel.error:
        return 31; // 红色
      case LogLevel.fatal:
        return 35; // 紫色
    }
  }
}

/// 文件输出器：将日志逐行追加写入指定文件，超限自动轮转归档。
///
/// 行为对齐 [LogStorage] 的文件面：
/// - **惰性打开**持久化 [IOSink]（首条 output 时才打开；父目录不存在时
///   递归创建）；初始字节数取磁盘已有大小，续写不清空。
/// - **内存跟踪**已写字节数（`utf8.encode` 长度累加），不逐行查磁盘。
/// - 超过 [maxFileSize] 时轮转：flush + close 旧流 → 当前文件重命名为
///   同目录归档文件（文件名加 `_yyyy-MM-dd_HHMMss` 时间戳后缀，无扩展名
///   路径不拼悬空点）→ 删除超出 [maxFileCount] 的最旧归档 → 重开新文件。
/// - 删旧只匹配本文件基名的 `基名_` 前缀归档，同目录其它文件不受影响。
/// - [dispose] 时 flush + close；dispose 后再 output 直接忽略。
/// - **无周期 flush**（与 LogStorage 的定时 flush 不同）：仅在轮转与
///   [dispose] 时刷盘，进程异常终止可能丢失尾部仍在 IOSink 缓冲的日志。
///
/// 写入行格式为 [LogEntry.toString]——含 error / stackTrace / extra 的条目
/// 占多行，**非按行解析格式**（需机器解析请用 LogStorage 的 JSON 行）。
/// 文件输出不是控制台输出（[isConsole] 为 false），不受
/// `LogEntry.suppressConsole` 的条目级压制影响。
///
/// ⚠️ 本文件引入 `dart:io` 后，整个 `log_output.dart`（含
/// [ConsoleLogOutput] / [BatchLogOutput]）在 web 平台不可编译。
class FileLogOutput extends LogOutput {
  /// 输出文件路径（父目录不存在时自动递归创建）。
  final String filePath;

  /// 单文件最大字节数，超出则轮转。
  final int maxFileSize;

  /// 保留的文件数量上限（活跃文件 + 归档合计）。
  final int maxFileCount;

  /// 持久化写入流（惰性打开）。
  IOSink? _fileSink;

  /// 当前活跃文件。
  File? _activeFile;

  /// 活跃文件已写字节数（内存跟踪，轮转时归零）。
  int _currentFileSize = 0;

  /// dispose 后不再接受输出。
  bool _disposed = false;

  FileLogOutput({
    required this.filePath,
    this.maxFileSize = 10 * 1024 * 1024, // 10MB
    this.maxFileCount = 10,
  });

  @override
  Future<void> output(LogEntry entry) async {
    if (_disposed) {
      return;
    }
    try {
      await _ensureSink();

      // 大小检查：基于内存跟踪的 [_currentFileSize]，不查磁盘。
      if (_currentFileSize >= maxFileSize) {
        await _rotate();
      }

      final sink = _fileSink;
      if (sink == null) {
        // 打开失败（如路径非法），错误已在 [_ensureSink] 内 debugPrint。
        return;
      }

      final line = '${entry.toString()}\n';
      sink.write(line);
      _currentFileSize += utf8.encode(line).length;
    } catch (e) {
      // developer.log 而非 debugPrint：默认 DebugPrintInterceptor 会把
      // debugPrint 捕获回 collector，失败路径用它会被再分发回本输出器，
      // 形成 失败→日志→分发→失败 的回环（ConsoleLogOutput 同理避开）。
      developer.log('FileLogOutput: output error: $e');
    }
  }

  /// 惰性打开持久化 [IOSink]；父目录不存在时递归创建（对齐 LogStorage）。
  ///
  /// 打开失败（路径为目录 / 无权限等）时保持 sink 为 null，下一条日志
  /// 会重试，不静默丢弃。
  Future<void> _ensureSink() async {
    if (_fileSink != null) {
      return;
    }
    try {
      final file = File(filePath);
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      // 初始大小取磁盘实际值，续写不清空（对齐 LogStorage）。
      _currentFileSize = await file.exists() ? await file.length() : 0;
      _activeFile = file;
      _fileSink = file.openWrite(mode: FileMode.append);
    } catch (e) {
      developer.log('FileLogOutput: failed to open log file: $e');
    }
  }

  /// 轮转：flush + close 旧流 → rename 归档 → 删超量归档 → 重开新文件。
  Future<void> _rotate() async {
    // 先置空再 flush/close：flush 抛错（磁盘满 / 权限丢失后 sink 已坏）
    // 也不能把坏 sink 留在字段里——否则 _ensureSink 因非空短路，后续
    // output 永远写进坏 sink 静默丢日志。坏 sink 直接丢弃，下条 output
    // 经 [_ensureSink] 重开自愈。
    final oldSink = _fileSink;
    _fileSink = null;
    if (oldSink != null) {
      try {
        await oldSink.flush();
        await oldSink.close();
      } catch (e) {
        developer.log('FileLogOutput: failed to flush before rotation: $e');
      }
    }

    final currentFile = _activeFile;
    final dir = currentFile?.parent;
    if (currentFile != null && dir != null && await currentFile.exists()) {
      final stem = path.basenameWithoutExtension(currentFile.path);
      final ext = path.extension(currentFile.path);
      final archivePath =
          path.join(dir.path, '${stem}_${_archiveSuffix(DateTime.now())}$ext');
      try {
        await currentFile.rename(archivePath);
      } catch (e) {
        // 归档失败不中断轮转：旧文件留在原地继续追加，待下次轮转再归档。
        developer.log('FileLogOutput: failed to archive log: $e');
      }
      await _deleteOverflowArchives(dir, stem);
    }

    _activeFile = File(filePath);
    _currentFileSize = 0;
    _fileSink = _activeFile!.openWrite(mode: FileMode.append);
  }

  /// 删除超出 [maxFileCount] 的最旧归档——只匹配本基名的 `stem_` 前缀
  /// 文件，同目录其它文件不受影响。
  Future<void> _deleteOverflowArchives(Directory dir, String stem) async {
    final archives = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && path.basename(entity.path).startsWith('${stem}_')) {
        archives.add(entity);
      }
    }
    if (archives.length >= maxFileCount) {
      archives
          .sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
      final filesToDelete = archives.take(archives.length - maxFileCount + 1);
      for (final file in filesToDelete) {
        await file.delete();
      }
    }
  }

  /// 归档文件名的时间戳后缀（`yyyy-MM-dd_HHMMss`）。
  String _archiveSuffix(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}'
        '-${two(date.month)}-${two(date.day)}'
        '_${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final sink = _fileSink;
    _fileSink = null;
    _activeFile = null;
    if (sink != null) {
      try {
        await sink.flush();
        await sink.close();
      } catch (e) {
        developer.log('FileLogOutput: dispose error: $e');
      }
    }
  }
}

/// 网络输出器（尚未实现——占位类）
///
/// ⚠️ 参见 [FileLogOutput]——直接构造会抛出 [UnimplementedError]。
class NetworkLogOutput extends LogOutput {
  /// 上报端点 URL。
  final String endpoint;

  /// 自定义请求头。
  final Map<String, String>? headers;

  /// 请求超时时长。
  final Duration timeout;

  NetworkLogOutput({
    required this.endpoint,
    this.headers,
    this.timeout = const Duration(seconds: 30),
  }) {
    throw UnimplementedError(
      'NetworkLogOutput 尚未实现，请勿直接实例化（当前为占位类，'
      'output 为空操作会导致日志静默丢失）。',
    );
  }

  @override
  Future<void> output(LogEntry entry) async {
    // TODO: 实现网络输出逻辑
    // 可以使用dio发送HTTP请求
  }
}

/// 批量输出器
/// 将日志批量收集后统一输出，提高性能。
///
/// 包装一个 [delegate] 输出器，缓冲达到 [batchSize] 或距上次 flush 超过
/// [batchInterval] 时统一 flush。即使后续无新日志，定时器也会触发 flush，
/// 避免缓冲日志无限期等待。
class BatchLogOutput extends LogOutput {
  /// 实际承载输出的委托输出器。
  final LogOutput delegate;

  /// 单批最大条数，达到即 flush。
  final int batchSize;

  /// 定时 flush 的最长间隔。
  final Duration batchInterval;

  final List<LogEntry> _buffer = [];
  DateTime? _lastFlushTime;

  /// 定时 flush 计时器：当缓冲区有日志但未达到 [batchSize] 时，保证在
  /// [batchInterval] 后仍会触发 flush，避免流量停止后缓冲日志无限期等待。
  Timer? _flushTimer;

  BatchLogOutput({
    required this.delegate,
    this.batchSize = 100,
    this.batchInterval = const Duration(seconds: 5),
  });

  /// 转发 [delegate] 的控制台标识——否则 `suppressConsole` 条目会经缓冲
  /// 逃逸到包装的控制台输出器（分发层只看最外层输出器的 [isConsole]）。
  @override
  bool get isConsole => delegate.isConsole;

  /// 如果尚无挂起的 flush 计时器，则启动一个 [batchInterval] 后触发的
  /// 单次 flush。
  void _armFlushTimer() {
    if (_flushTimer != null) {
      return;
    }
    _flushTimer = Timer(batchInterval, () {
      _flushTimer = null;
      flush();
    });
  }

  @override
  Future<void> output(LogEntry entry) async {
    _buffer.add(entry);

    final now = DateTime.now();
    final lastFlush = _lastFlushTime;
    final shouldFlush = _buffer.length >= batchSize ||
        (lastFlush != null && now.difference(lastFlush) >= batchInterval);

    if (shouldFlush) {
      await flush();
    } else {
      // 即使后续没有新日志到来，定时器也会在 batchInterval 后触发 flush。
      _armFlushTimer();
    }
  }

  Future<void> flush() async {
    if (_buffer.isEmpty) {
      return;
    }

    // 取消挂起的定时器——本次 flush 已经负责清空缓冲区。
    _flushTimer?.cancel();
    _flushTimer = null;

    final entries = List<LogEntry>.from(_buffer);
    _buffer.clear();
    _lastFlushTime = DateTime.now();

    // 每条 delegate.output 独立 try/catch：单条失败不影响其它条目的输出，
    // 也不会因为一条异常中断整个 flush 循环。
    for (final entry in entries) {
      try {
        await delegate.output(entry);
      } catch (e) {
        debugPrint('BatchLogOutput: delegate.output error: $e');
      }
    }
  }

  @override
  Future<void> dispose() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
    await delegate.dispose();
  }
}
