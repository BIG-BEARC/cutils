// Flutter imports:
import 'package:flutter/material.dart';

import '../log_entry.dart';
import 'log_viewer_theme.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志查看器条目卡片：级别配色结构化卡片，点击展开完整详情

/// 日志查看器条目卡片：把一条 [LogEntry] 渲染为 talker 风格的结构化卡片。
///
/// 收起态（行 1）：`HH:mm:ss.SSS` 时间 + 级别徽章（Key
/// `log_viewer_level_badge`，底色取 [LogViewerTheme.colorOf]）+ tag 芯片 +
/// 单行消息（超长 ellipsis，按级别色着色）；[LogLevel.fatal] 卡片左侧
/// 色条加粗（6px，其余 3px）。
///
/// 点击卡片（InkWell）展开 / 收起详情区：完整 message / error / 堆栈
/// （等宽字体区）/ extra 逐键值行。
///
/// 网络条目（[LogEntry.extra] 含 `method` 键即判为网络卡）复用同一骨架：
/// method 徽章替换级别徽章位置、消息位显示 url、行尾附状态码
/// （[LogViewerTheme.statusColorOf] 着色，null 显示 FAILED）与耗时。
///
/// 颜色一律取 [LogViewerTheme]。本类为 StatelessWidget：展开 / 收起的
/// 交互状态由内部私有的 StatefulWidget 持有，条目数据本身不可变。
class LogViewerEntryTile extends StatelessWidget {
  /// 构造条目卡片。
  const LogViewerEntryTile({super.key, required this.entry});

  /// 被渲染的日志条目。
  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    return _TileBody(entry: entry);
  }
}

/// 持有展开 / 收起状态的卡片主体（[LogViewerEntryTile] 的私有实现）。
class _TileBody extends StatefulWidget {
  const _TileBody({required this.entry});

  final LogEntry entry;

  @override
  State<_TileBody> createState() => _TileBodyState();
}

class _TileBodyState extends State<_TileBody> {
  /// 展开态：`true` 时在行 1 下方显示完整详情区。
  bool _expanded = false;

  /// 切换展开 / 收起。
  void _toggle() {
    setState(() {
      _expanded = !_expanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    // 网络条目判定契约：extra 含 'method' 键即网络卡（打点方固定写入该键）
    final isNetwork = entry.extra?.containsKey('method') ?? false;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      // Material 承载 InkWell 的水波（颜色即卡片底色，圆角同步裁剪）
      child: Material(
        color: LogViewerTheme.cardColor,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _toggle,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 左侧级别色条：fatal 加粗强调（6px），其余 3px
              Container(
                width: entry.level == LogLevel.fatal ? 6.0 : 3.0,
                color: LogViewerTheme.colorOf(entry.level),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      isNetwork
                          ? _buildNetworkRow(entry)
                          : _buildNormalRow(entry),
                      if (_expanded) _buildDetails(entry),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 通用条目行 1：时间 + 级别徽章 + tag 芯片 + 单行消息。
  Widget _buildNormalRow(LogEntry entry) {
    return Row(
      children: [
        _timeText(entry),
        const SizedBox(width: 6),
        _badge(
          entry.level.name.toUpperCase(),
          LogViewerTheme.colorOf(entry.level),
          key: const Key('log_viewer_level_badge'),
        ),
        const SizedBox(width: 6),
        _tagChip(entry.tag),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            entry.message,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // 消息按级别色着色（视觉规格表：徽章 / 消息共用级别色）
            style: TextStyle(
              fontSize: 12,
              color: LogViewerTheme.colorOf(entry.level),
            ),
          ),
        ),
      ],
    );
  }

  /// 网络条目行 1：时间 + method 徽章 + tag 芯片 + url + 状态码 + 耗时。
  Widget _buildNetworkRow(LogEntry entry) {
    // isNetwork 已保证 extra 非空且含 'method' 键
    final extra = entry.extra!;
    final statusCode = extra['statusCode'] as int?;
    final durationMs = extra['durationMs'] as int?;
    return Row(
      children: [
        _timeText(entry),
        const SizedBox(width: 6),
        // method 徽章替换级别徽章位置；底色沿用级别色（severity 一眼可辨）
        _badge(
          (extra['method'] as String?) ?? '',
          LogViewerTheme.colorOf(entry.level),
        ),
        const SizedBox(width: 6),
        _tagChip(entry.tag),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            (extra['url'] as String?) ?? entry.message,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: LogViewerTheme.textColor,
            ),
          ),
        ),
        const SizedBox(width: 6),
        // 状态码：null（未达响应）显示 FAILED，按 statusColorOf 着色
        Text(
          statusCode?.toString() ?? 'FAILED',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
            color: LogViewerTheme.statusColorOf(statusCode),
          ),
        ),
        if (durationMs != null) ...[
          const SizedBox(width: 6),
          Text(
            '${durationMs}ms',
            style: const TextStyle(
              fontSize: 10,
              color: LogViewerTheme.subTextColor,
            ),
          ),
        ],
      ],
    );
  }

  /// 展开详情区：完整消息 / error / 堆栈（等宽字体区）/ extra 逐键值行。
  Widget _buildDetails(LogEntry entry) {
    final extra = entry.extra;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _detailLabel('message'),
          Text(
            entry.message,
            style: const TextStyle(
              fontSize: 12,
              color: LogViewerTheme.textColor,
            ),
          ),
          if (entry.error != null) ...[
            _detailLabel('error'),
            Text(
              entry.error.toString(),
              style: const TextStyle(
                fontSize: 12,
                color: LogViewerTheme.errorColor,
              ),
            ),
          ],
          if (entry.stackTrace != null) ...[
            _detailLabel('stack'),
            // 堆栈等宽折叠区：深底色块与正文区隔
            Container(
              width: double.infinity,
              color: LogViewerTheme.backgroundColor,
              padding: const EdgeInsets.all(8),
              child: Text(
                entry.stackTrace.toString(),
                style: const TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: LogViewerTheme.textColor,
                ),
              ),
            ),
          ],
          if (extra != null && extra.isNotEmpty) ...[
            _detailLabel('extra'),
            // 逐键值行：null 值原样显示（打点契约 extra 恒含全键）
            for (final key in extra.keys)
              Text(
                '$key: ${extra[key]}',
                style: const TextStyle(
                  fontSize: 11,
                  color: LogViewerTheme.subTextColor,
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// 徽章：实底色块 + 加粗标签（[key] 供测试与面板定位级别徽章）。
  Widget _badge(String text, Color color, {Key? key}) {
    return Container(
      key: key,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: _badgeForeground(color),
        ),
      ),
    );
  }

  /// 徽章前景色：按底色亮度取深 / 白保证对比度
  /// （深红 fatal 底 → 白字，其余亮色底 → 面板深底色字）。
  Color _badgeForeground(Color background) {
    return background.computeLuminance() > 0.25
        ? LogViewerTheme.backgroundColor
        : Colors.white;
  }

  /// tag 芯片：中性底色小标签。
  Widget _tagChip(String tag) {
    return Container(
      color: LogViewerTheme.chipColor,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        tag,
        style: const TextStyle(
          fontSize: 10,
          color: LogViewerTheme.subTextColor,
        ),
      ),
    );
  }

  /// 时间文本（`HH:mm:ss.SSS`，等宽字体对齐）。
  Text _timeText(LogEntry entry) {
    return Text(
      _formatTime(entry.timestamp),
      style: const TextStyle(
        fontSize: 10,
        fontFamily: 'monospace',
        color: LogViewerTheme.subTextColor,
      ),
    );
  }

  /// 详情区小节标签。
  Widget _detailLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: LogViewerTheme.subTextColor,
        ),
      ),
    );
  }
}

/// 两位补零（`5` -> `05`）。
String _two(int n) => n.toString().padLeft(2, '0');

/// 时间格式化为 `HH:mm:ss.SSS`（毫秒三位补零）。
String _formatTime(DateTime t) =>
    '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}'
    '.${t.millisecond.toString().padLeft(3, '0')}';
