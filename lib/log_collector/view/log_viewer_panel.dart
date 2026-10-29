// Dart imports:
import 'dart:async';

// Flutter imports:
import 'package:flutter/material.dart';

import '../log_collector.dart';
import '../log_entry.dart';
import 'log_viewer_data.dart';
import 'log_viewer_entry_tile.dart';
import 'log_viewer_theme.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志查看器全屏面板页

/// 全屏日志面板页：工具栏（搜索 / 级别阈值 / 时间窗 / 导出）+ 虚拟化列表 +
/// 实时刷新。
///
/// 数据面职责划分：
/// - **窗口 / 级别阈值过滤在装配层**——工具栏变更后带参重拉 [loadViewerLogs]；
/// - **关键词搜索在面板本地**——仅对已装配条目做 message / tag `contains`
///   过滤，不触发重拉。
///
/// 列表按装配结果（timestamp 升序）**倒序**展示——最新条目在最上。
///
/// 实时刷新：[liveUpdates] 事件仅作「有新日志」信号（列表数据一律以装配层
/// 重拉结果为准，避免流与存储双源不一致），**丢弃式节流**合帧——首个事件
/// 启动 200ms 单发 Timer，窗口期内后续事件丢弃，到期重拉装配层。
///
/// 面板**只读 + 导出**：不暴露 clearLogs 等删除 API（设计裁决：数据破坏面
/// 不进查看器）。颜色一律取 [LogViewerTheme]。
class LogViewerPanel extends StatefulWidget {
  /// 构造全屏日志面板。
  const LogViewerPanel({super.key, this.liveUpdates, this.initialMinLevel});

  /// 实时刷新流（null = 不做实时刷新；宿主通常传入
  /// LogViewerController.stream）。
  final Stream<LogEntry>? liveUpdates;

  /// 初始级别阈值（null = 全部级别）。
  final LogLevel? initialMinLevel;

  @override
  State<LogViewerPanel> createState() => LogViewerPanelState();
}

/// [LogViewerPanel] 的状态。
///
/// [loaded] 暴露最近一次装配 Future——测试等待首屏 / 过滤重拉完成用。
class LogViewerPanelState extends State<LogViewerPanel> {
  /// 丢弃式节流窗口（简报钉定 200ms 合帧）。
  static const Duration _throttleWindow = Duration(milliseconds: 200);

  /// 「最近 1 小时」时间窗长度（默认窗口，可切「全部」）。
  static const Duration _recentWindow = Duration(hours: 1);

  /// 最近一次装配 Future（initState 首次赋值，此后每次重拉覆盖）。
  @visibleForTesting
  Future<void> loaded = Future<void>.value();

  /// 装配结果（[loadViewerLogs] 升序返回；展示时倒序）。
  List<LogEntry> _entries = const <LogEntry>[];

  /// 面板本地关键词（空 = 不过滤）。
  String _keyword = '';

  /// 当前级别阈值（null = 全部级别），初值取 [LogViewerPanel.initialMinLevel]。
  LogLevel? _minLevel;

  /// 时间窗：`true` = 全部；`false` = 最近 1 小时（默认）。
  bool _allWindow = false;

  /// 搜索框控制器。
  final TextEditingController _searchController = TextEditingController();

  /// [LogViewerPanel.liveUpdates] 订阅（null = 未订阅）。
  StreamSubscription<LogEntry>? _liveSubscription;

  /// 节流合帧单发 Timer（非 null = 窗口期内有 dirty 未重拉）。
  Timer? _throttleTimer;

  /// 装配重拉代数号：每次 [_doReload] 开头自增，await 返回后不匹配即丢弃
  /// （快速连续切阈值 / 时间窗时，晚返回的旧装配不得覆盖新状态）。
  int _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _minLevel = widget.initialMinLevel;
    _liveSubscription =
        widget.liveUpdates?.listen((_) => _scheduleThrottledReload());
    unawaited(_reload());
  }

  @override
  void didUpdateWidget(covariant LogViewerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 流实例变化时重挂订阅（Task 7 常规传同一流实例，此处保正确性兜底）。
    if (widget.liveUpdates != oldWidget.liveUpdates) {
      _liveSubscription?.cancel();
      _liveSubscription =
          widget.liveUpdates?.listen((_) => _scheduleThrottledReload());
    }
  }

  @override
  void dispose() {
    _liveSubscription?.cancel();
    _throttleTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// 重拉装配层（当前窗口 / 阈值），并把 [loaded] 指向本次装配 Future。
  Future<void> _reload() {
    return loaded = _doReload();
  }

  Future<void> _doReload() async {
    final generation = ++_reloadGeneration;
    // 时间窗起点按重拉时刻现算（「最近 1 小时」随时间滑动，简报钉定形态）。
    final windowStart =
        _allWindow ? null : DateTime.now().subtract(_recentWindow);
    final entries =
        await loadViewerLogs(windowStart: windowStart, minLevel: _minLevel);
    if (!mounted || generation != _reloadGeneration) {
      return; // 面板已卸载，或期间又发起了新的重拉——过期结果丢弃。
    }
    setState(() {
      _entries = entries;
    });
  }

  /// 丢弃式节流：首个事件启动 200ms 单发 Timer，窗口期内后续事件丢弃
  /// （到期一次重拉即覆盖合帧期内全部新日志）。
  void _scheduleThrottledReload() {
    if (_throttleTimer != null) {
      return; // 窗口期内已有 pending 重拉——本事件丢弃
    }
    _throttleTimer = Timer(_throttleWindow, () {
      _throttleTimer = null;
      unawaited(_reload());
    });
  }

  /// 级别阈值变更：重拉装配层（阈值过滤归属装配层，r3-#2）。
  void _onMinLevelChanged(LogLevel? level) {
    if (_minLevel == level) {
      return;
    }
    setState(() {
      _minLevel = level;
    });
    unawaited(_reload());
  }

  /// 时间窗切换（`true` = 全部 / `false` = 最近 1 小时）：重拉装配层。
  void _onWindowChanged(bool allWindow) {
    if (_allWindow == allWindow) {
      return;
    }
    setState(() {
      _allWindow = allWindow;
    });
    unawaited(_reload());
  }

  /// 导出：成功 SnackBar `已导出: <path>`；返回 null（无日志可导出）提示
  /// `暂无日志可导出`；存储层抛错（如平台通道 / IO 失败）提示 `导出失败`。
  Future<void> _exportLogs() async {
    // await 前取 messenger，规避 build context 跨异步使用
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      final file = await logCollector.exportLogs();
      message = file == null ? '暂无日志可导出' : '已导出: ${file.path}';
    } catch (_) {
      message = '导出失败';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    // 面板本地关键词过滤（r3-#2）：message / tag contains，不重拉装配层；
    // 装配结果倒序展示（最新在上）。
    final keyword = _keyword;
    final visible = _entries
        .where(
          (entry) =>
              keyword.isEmpty ||
              entry.message.contains(keyword) ||
              entry.tag.contains(keyword),
        )
        .toList()
        .reversed
        .toList();

    return Scaffold(
      backgroundColor: LogViewerTheme.backgroundColor,
      appBar: AppBar(
        backgroundColor: LogViewerTheme.backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('日志查看器'),
        titleTextStyle: const TextStyle(
          color: LogViewerTheme.textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: const IconThemeData(color: LogViewerTheme.textColor),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: _buildToolbar(),
            ),
            const Divider(color: LogViewerTheme.chipColor, height: 1),
            Expanded(
              child: visible.isEmpty
                  ? const Center(
                      child: Text(
                        '暂无日志',
                        style: TextStyle(
                          color: LogViewerTheme.subTextColor,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.builder(
                      key: const Key('log_viewer_list'),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: visible.length,
                      // IntrinsicHeight：条目卡内部用 CrossAxisAlignment.stretch
                      // 撑满级左侧色条，需要**有界**纵向上界；ListView 给子项的
                      // 高度约束是无界的——包一层以内容高度收紧（tile 文件按
                      // 约束不动，适配在面板侧做）。
                      itemBuilder: (context, index) => IntrinsicHeight(
                        child: LogViewerEntryTile(entry: visible[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// 工具栏第一行：搜索框（本地过滤）+ 导出按钮；第二行：级别阈值下拉 +
  /// 时间窗切换。
  Widget _buildToolbar() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('log_viewer_search_field'),
                controller: _searchController,
                onChanged: (value) => setState(() {
                  _keyword = value;
                }),
                style: const TextStyle(
                  color: LogViewerTheme.textColor,
                  fontSize: 13,
                ),
                decoration: InputDecoration(
                  hintText: '搜索 message / tag',
                  hintStyle: const TextStyle(
                    color: LogViewerTheme.subTextColor,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: LogViewerTheme.subTextColor,
                    size: 18,
                  ),
                  filled: true,
                  fillColor: LogViewerTheme.cardColor,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            IconButton(
              key: const Key('log_viewer_export_button'),
              onPressed: _exportLogs,
              tooltip: '导出日志',
              color: LogViewerTheme.textColor,
              icon: const Icon(Icons.file_download, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            DropdownButton<LogLevel?>(
              key: const Key('log_viewer_level_dropdown'),
              value: _minLevel,
              dropdownColor: LogViewerTheme.cardColor,
              iconEnabledColor: LogViewerTheme.subTextColor,
              style: const TextStyle(
                color: LogViewerTheme.textColor,
                fontSize: 13,
              ),
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem<LogLevel?>(
                  value: null,
                  child: Text('全部级别'),
                ),
                ...LogLevel.values.map(
                  (level) => DropdownMenuItem<LogLevel?>(
                    value: level,
                    child: Text(level.name),
                  ),
                ),
              ],
              onChanged: _onMinLevelChanged,
            ),
            const Spacer(),
            _windowChip(
              label: '最近 1 小时',
              selected: !_allWindow,
              onPressed: () => _onWindowChanged(false),
            ),
            _windowChip(
              label: '全部',
              selected: _allWindow,
              onPressed: () => _onWindowChanged(true),
            ),
          ],
        ),
      ],
    );
  }

  /// 时间窗切换片：选中态 chipColor 底 + 正文色，未选中弱化为次级色。
  Widget _windowChip({
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          backgroundColor:
              selected ? LogViewerTheme.chipColor : Colors.transparent,
          foregroundColor:
              selected ? LogViewerTheme.textColor : LogViewerTheme.subTextColor,
          textStyle: const TextStyle(fontSize: 12),
        ),
        child: Text(label),
      ),
    );
  }
}
