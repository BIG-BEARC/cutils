// getBusinessDate — absorbed (as capability, rewritten) from
// saas_pos_smart_edition `lib/shared/utils/business_time_utils.dart`.
//
// Strict TDD: written first. Deviations from the source on purpose:
// - invalid cutoff strings throw ArgumentError instead of being silently
//   swallowed (cutils not-silent baseline);
// - the result is the cutoff instant itself (not midnight) — callers get
//   an unambiguous "business day anchor" they can format or compare.

import 'package:cutils/datetime/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('B1 无截止线', () {
    test('返回结账时刻（原值相等）', () {
      final t = DateTime(2026, 10, 12, 15, 30);
      expect(DateTimeUtils.getBusinessDate(checkoutTime: t), t);
    });
  });

  group('B2 归属规则（返回截止时刻，非日界 00:00）', () {
    test('结账晚于截止线 → 归当天截止时刻', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 12, 23, 0, 0),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 10, 12, 4, 0, 0));
    });

    test('结账早于截止线 → 归前一天截止时刻', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 12, 3, 0, 0),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 10, 11, 4, 0, 0));
    });

    test('恰等于截止线 → 归当天（含等于）', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 12, 4, 0, 0),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 10, 12, 4, 0, 0));
    });

    test('跨月回退（10 月 1 日凌晨 → 9 月 30 日）', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 1, 2, 0, 0),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 9, 30, 4, 0, 0));
    });

    test('跨年回退（1 月 1 日凌晨 → 上年 12 月 31 日）', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 1, 1, 2, 0, 0),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2025, 12, 31, 4, 0, 0));
    });
  });

  group('B3 非法截止线抛 ArgumentError（不静默基线）', () {
    test('段数不是 3', () {
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: '04:00',
        ),
        throwsArgumentError,
      );
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: '04:00:00.000',
        ),
        throwsArgumentError,
      );
    });

    test('段值非法（非数字 / 越界）', () {
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: 'ab:00:00',
        ),
        throwsArgumentError,
      );
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: '25:00:00',
        ),
        throwsArgumentError,
      );
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: '04:60:00',
        ),
        throwsArgumentError,
      );
      expect(
        () => DateTimeUtils.getBusinessDate(
          checkoutTime: DateTime(2026, 10, 12, 3),
          cutoffTime: '04:00:60',
        ),
        throwsArgumentError,
      );
    });
  });

  group('B4 UTC 输入按本地时区折算（日切线是本地墙钟语义）', () {
    test('UTC 输入与等价本地输入归属一致（回归锚：修复前不一致）', () {
      // 同一时刻的 UTC 表达与本地表达。
      final localInput = DateTime(2026, 10, 12, 3);
      final utcInput = localInput.toUtc();

      final fromLocal = DateTimeUtils.getBusinessDate(
        checkoutTime: localInput,
        cutoffTime: '04:00:00',
      );
      final fromUtc = DateTimeUtils.getBusinessDate(
        checkoutTime: utcInput,
        cutoffTime: '04:00:00',
      );
      expect(fromUtc, fromLocal);
    });

    test('UTC 输入归属日凌晨 3 点到前一天（本地视角）', () {
      // 本地 2026-10-12 03:00（早于 04:00 日切线 → 归前一天）。
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 12, 3).toUtc(),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 10, 11, 4, 0, 0));
    });

    test('UTC 输入归属晚间 23 点到当天', () {
      final got = DateTimeUtils.getBusinessDate(
        checkoutTime: DateTime(2026, 10, 12, 23).toUtc(),
        cutoffTime: '04:00:00',
      );
      expect(got, DateTime(2026, 10, 12, 4, 0, 0));
    });

    test('未提供截止线时 UTC 原样返回（不做折算）', () {
      final t = DateTime.utc(2026, 10, 12, 3);
      expect(DateTimeUtils.getBusinessDate(checkoutTime: t), t);
    });
  });
}
