// Flutter imports:
import 'package:flutter/material.dart';

import '../log_entry.dart';

/// * @Author: chuxiong
/// * @Created at: 2026/10/27
/// * @Email:
/// * @Company: 嘉联支付
/// * description 日志查看器视觉常量（仅深色主题，级别配色对标 talker / Logcat 同语义配色）

/// 日志查看器主题：集中管理查看器面板与条目卡片的全部视觉常量。
///
/// 配色取自设计方案 §4 视觉规格表——级别六色对标行业惯例（talker /
/// Android Logcat 同语义配色，抄规格不搬码）；面板仅深色主题（日志
/// 工具惯例，浅色适配不在本期范围）。
///
/// 条目卡片（`LogViewerEntryTile`）所用颜色一律取本类，禁止散落魔数。
class LogViewerTheme {
  LogViewerTheme._(); // 纯常量类，禁止实例化

  // ---------- 基础配色 ----------

  /// 面板底色（深色）
  static const Color backgroundColor = Color(0xFF1E1E1E);

  /// 条目卡片底色（较面板底色略亮一档，形成卡片层次）
  static const Color cardColor = Color(0xFF252526);

  /// 正文文字颜色
  static const Color textColor = Color(0xFFD4D4D4);

  /// 次要文字颜色（时间 / 耗时 / 分区标签）
  static const Color subTextColor = Color(0xFF9E9E9E);

  /// tag 芯片底色
  static const Color chipColor = Color(0xFF3A3A3C);

  // ---------- 级别六色（视觉规格表） ----------

  /// verbose 级别颜色（灰）
  static const Color verboseColor = Color(0xFF9E9E9E);

  /// debug 级别颜色（蓝）
  static const Color debugColor = Color(0xFF64B5F6);

  /// info 级别颜色（绿）
  static const Color infoColor = Color(0xFF81C784);

  /// warning 级别颜色（琥珀）
  static const Color warningColor = Color(0xFFFFB74D);

  /// error 级别颜色（红）
  static const Color errorColor = Color(0xFFE57373);

  /// fatal 级别颜色（深红，配套卡片左侧色条加粗）
  static const Color fatalColor = Color(0xFFD32F2F);

  /// 级别 → 颜色映射（徽章底色 / 消息着色 / 左侧色条共用）。
  static Color colorOf(LogLevel level) {
    switch (level) {
      case LogLevel.verbose:
        return verboseColor;
      case LogLevel.debug:
        return debugColor;
      case LogLevel.info:
        return infoColor;
      case LogLevel.warning:
        return warningColor;
      case LogLevel.error:
        return errorColor;
      case LogLevel.fatal:
        return fatalColor;
    }
  }

  /// HTTP 状态码 → 颜色映射（网络卡状态码着色）：
  /// 2xx→绿、4xx→琥珀、5xx→红、null / 其他（含 3xx）→灰。
  static Color statusColorOf(int? statusCode) {
    if (statusCode == null) {
      return verboseColor;
    }
    if (statusCode >= 200 && statusCode < 300) {
      return infoColor;
    }
    if (statusCode >= 400 && statusCode < 500) {
      return warningColor;
    }
    if (statusCode >= 500 && statusCode < 600) {
      return errorColor;
    }
    return verboseColor;
  }
}
