import 'package:cutils/datetime/data_formats.dart';
import 'package:cutils/datetime/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DateTimeUtils 类存在且可格式化', () {
    final dt = DateTime(2026, 8, 7, 9, 30, 5);
    expect(
      DateTimeUtils.formatDate(dt, format: 'yyyy-MM-dd HH:mm:ss'),
      '2026-08-07 09:30:05',
    );
  });

  // F1 — SSS milliseconds must always be 3 digits.
  group('F1 SSS millisecond format', () {
    test('ms < 10 pads to 3 digits', () {
      final dt = DateTime(2026, 8, 7, 9, 30, 5, 5);
      expect(DateTimeUtils.formatDate(dt, format: 'SSS'), '005');
    });

    test('ms < 100 pads to 3 digits', () {
      final dt = DateTime(2026, 8, 7, 9, 30, 5, 50);
      expect(DateTimeUtils.formatDate(dt, format: 'SSS'), '050');
    });

    test('ms >= 100 stays 3 digits', () {
      final dt = DateTime(2026, 8, 7, 9, 30, 5, 123);
      expect(DateTimeUtils.formatDate(dt, format: 'SSS'), '123');
    });

    test('SSS composes correctly inside a full format string', () {
      final dt = DateTime(2026, 8, 7, 9, 30, 5, 5);
      expect(
        DateTimeUtils.formatDate(dt, format: 'yyyy-MM-dd HH:mm:ss.SSS'),
        '2026-08-07 09:30:05.005',
      );
    });
  });

  // F2 — isToday must honor isUtc when locMs is supplied.
  group('F2 isToday honors isUtc in locMs branch', () {
    test('UTC boundary instant agrees with same-zone UTC now', () {
      // An instant near the UTC midnight boundary whose UTC calendar day
      // differs from its local calendar day in most non-UTC zones.
      // 2026-08-07 23:30 UTC.
      final utcMs = DateTime.utc(2026, 8, 7, 23, 30).millisecondsSinceEpoch;

      // isUtc:true → both `old` and `now` constructed in UTC, so the
      // day comparison is consistent regardless of the host's local zone.
      final isUtcToday = DateTimeUtils.isToday(
        utcMs,
        isUtc: true,
        locMs: utcMs,
      );

      // Reference: same zone (UTC) comparison via DateTime directly.
      final nowUtc = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
      final oldUtc = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
      final reference = nowUtc.year == oldUtc.year &&
          nowUtc.month == oldUtc.month &&
          nowUtc.day == oldUtc.day;

      expect(isUtcToday, isTrue);
      expect(isUtcToday, reference);
    });

    test('local (isUtc:false) locMs branch still works for a local instant',
        () {
      final localMs = DateTime(2026, 8, 7, 12, 0).millisecondsSinceEpoch;
      expect(
        DateTimeUtils.isToday(localMs, isUtc: false, locMs: localMs),
        isTrue,
      );
    });
  });

  // 吸收自 blankj TimeUtils.millis2FitTimeSpan —— 时长按天/时/分/秒/毫秒拆解。
  group('formatFitTimeSpan 时长精度拆解', () {
    test('93784005ms 全拆解', () {
      expect(DateTimeUtils.formatFitTimeSpan(93784005), '1天2小时3分钟4秒5毫秒');
    });

    test('millis 0 返回 0+最深单位（默认 precision 5 → 毫秒）', () {
      expect(DateTimeUtils.formatFitTimeSpan(0), '0毫秒');
    });

    test('millis 0 且 precision 3 → 0分钟', () {
      expect(DateTimeUtils.formatFitTimeSpan(0, precision: 3), '0分钟');
    });

    test('负数加 - 前缀', () {
      expect(DateTimeUtils.formatFitTimeSpan(-1), '-1毫秒');
    });

    test('零值单位跳过', () {
      expect(DateTimeUtils.formatFitTimeSpan(3605000), '1小时5秒');
    });

    test('precision 2 截断到小时', () {
      expect(DateTimeUtils.formatFitTimeSpan(93784005, precision: 2), '1天2小时');
    });

    test('precision 超 5 clamp 到 5', () {
      expect(DateTimeUtils.formatFitTimeSpan(93784005, precision: 9),
          '1天2小时3分钟4秒5毫秒');
    });

    test('precision 0 → null', () {
      expect(DateTimeUtils.formatFitTimeSpan(100, precision: 0), isNull);
    });

    test('自定义 units', () {
      expect(
          DateTimeUtils.formatFitTimeSpan(93784005,
              units: ['d', 'h', 'm', 's', 'ms']),
          '1d2h3m4s5ms');
    });

    test('units 长度非 5 → ArgumentError', () {
      expect(
          () => DateTimeUtils.formatFitTimeSpan(1, units: ['d', 'h', 'm', 's']),
          throwsArgumentError);
    });

    test('units 长度错时即使 precision 0 也先抛 ArgumentError', () {
      expect(
          () => DateTimeUtils.formatFitTimeSpan(1,
              precision: 0, units: ['d', 'h', 'm', 's']),
          throwsArgumentError);
    });

    test('不足最粗单位返回空串（Java 对齐，文档写明）', () {
      expect(DateTimeUtils.formatFitTimeSpan(500, precision: 1), '');
    });
  });

  // 吸收自 blankj TimeUtils —— 上/下午判定（12 点边界归 PM）。
  group('isAm / isPm', () {
    test('11 点是 AM 不是 PM', () {
      final dt = DateTime(2026, 8, 7, 11, 59);
      expect(DateTimeUtils.isAm(dt), isTrue);
      expect(DateTimeUtils.isPm(dt), isFalse);
    });

    test('12 点边界：PM 不是 AM', () {
      final dt = DateTime(2026, 8, 7, 12, 0);
      expect(DateTimeUtils.isAm(dt), isFalse);
      expect(DateTimeUtils.isPm(dt), isTrue);
    });

    test('0 点是 AM', () {
      expect(DateTimeUtils.isAm(DateTime(2026, 8, 7, 0, 30)), isTrue);
    });

    test('23 点是 PM', () {
      expect(DateTimeUtils.isPm(DateTime(2026, 8, 7, 23, 59)), isTrue);
    });
  });

  // 吸收自 blankj TimeUtils —— 生肖（公历年 % 12）/ 星座（月日边界表）。
  group('生肖 / 星座', () {
    test('生肖锚定年：2016 猴 / 2000 龙 / 2020 鼠 / 2021 牛', () {
      expect(DateTimeUtils.getChineseZodiacByYear(2016), '猴');
      expect(DateTimeUtils.getChineseZodiacByYear(2000), '龙');
      expect(DateTimeUtils.getChineseZodiacByYear(2020), '鼠');
      expect(DateTimeUtils.getChineseZodiacByYear(2021), '牛');
    });

    test('getChineseZodiac 按 DateTime 取年（2026 → 马）', () {
      expect(DateTimeUtils.getChineseZodiac(DateTime(2026, 3, 1)), '马');
    });

    test('星座边界日两侧：1 月 20/19', () {
      expect(DateTimeUtils.getZodiacByMonthDay(1, 20), '水瓶座');
      expect(DateTimeUtils.getZodiacByMonthDay(1, 19), '摩羯座');
    });

    test('星座边界日两侧：12 月 22/21', () {
      expect(DateTimeUtils.getZodiacByMonthDay(12, 22), '摩羯座');
      expect(DateTimeUtils.getZodiacByMonthDay(12, 21), '射手座');
    });

    test('星座边界日两侧：7 月 23/22', () {
      expect(DateTimeUtils.getZodiacByMonthDay(7, 23), '狮子座');
      expect(DateTimeUtils.getZodiacByMonthDay(7, 22), '巨蟹座');
    });

    test('getZodiac 按 DateTime 取月日（8 月 7 → 狮子座）', () {
      expect(DateTimeUtils.getZodiac(DateTime(2026, 8, 7)), '狮子座');
    });

    test('month/day 越界抛 ArgumentError', () {
      expect(
          () => DateTimeUtils.getZodiacByMonthDay(13, 1), throwsArgumentError);
      expect(
          () => DateTimeUtils.getZodiacByMonthDay(0, 1), throwsArgumentError);
      expect(
          () => DateTimeUtils.getZodiacByMonthDay(1, 0), throwsArgumentError);
      expect(
          () => DateTimeUtils.getZodiacByMonthDay(1, 32), throwsArgumentError);
    });
  });

  // 吸收自 blankj TimeUtils.string2Date —— 按模式解析字符串（手写 parser）。
  group('按模式解析 getDateTime(format:)', () {
    test('标准全格式', () {
      final dt = DateTimeUtils.getDateTime('2026-08-07 09:30:05',
          format: 'yyyy-MM-dd HH:mm:ss');
      expect(dt, DateTime(2026, 8, 7, 9, 30, 5));
    });

    test('中文格式（DateFormats.ZH_FULL）', () {
      final dt = DateTimeUtils.getDateTime('2026年08月07日 09时30分05秒',
          format: DateFormats.ZH_FULL);
      expect(dt, DateTime(2026, 8, 7, 9, 30, 5));
    });

    test('单字母 token 宽松位数', () {
      final dt =
          DateTimeUtils.getDateTime('2026-8-7 9:3:5', format: 'yyyy-M-d H:m:s');
      expect(dt, DateTime(2026, 8, 7, 9, 3, 5));
    });

    test('SSS 毫秒', () {
      final dt = DateTimeUtils.getDateTime('2026-08-07 09:30:05.005',
          format: 'yyyy-MM-dd HH:mm:ss.SSS');
      expect(dt, DateTime(2026, 8, 7, 9, 30, 5, 5));
    });

    test('yy 世纪锚点 2000+', () {
      final dt = DateTimeUtils.getDateTime('26-08-07', format: 'yy-MM-dd');
      expect(dt, DateTime(2026, 8, 7));
    });

    test('相邻数字 token 无分隔符（yyyyMMdd）', () {
      final dt = DateTimeUtils.getDateTime('20260807', format: 'yyyyMMdd');
      expect(dt, DateTime(2026, 8, 7));
    });

    test('缺省字段锚点 1970（MM-dd）', () {
      final dt = DateTimeUtils.getDateTime('08-07', format: 'MM-dd');
      expect(dt, DateTime(1970, 8, 7));
    });

    test('isUtc: true 按 UTC 字段构造', () {
      final dt = DateTimeUtils.getDateTime('2026-08-07 09:30:05',
          format: 'yyyy-MM-dd HH:mm:ss', isUtc: true);
      expect(dt!.isUtc, isTrue);
      expect(DateTime.utc(2026, 8, 7, 9, 30, 5).millisecondsSinceEpoch,
          dt.millisecondsSinceEpoch);
    });

    test('归一化陷阱：2020-13-40 → null（不得静默变 2021-02-09）', () {
      expect(DateTimeUtils.getDateTime('2020-13-40', format: 'yyyy-MM-dd'),
          isNull);
    });

    test('2 月边界：闰年 29 生效 / 平年 29 → null', () {
      expect(DateTimeUtils.getDateTime('2020-02-29', format: 'yyyy-MM-dd'),
          DateTime(2020, 2, 29));
      expect(DateTimeUtils.getDateTime('2021-02-29', format: 'yyyy-MM-dd'),
          isNull);
    });

    test('时分秒越界 → null（24:00 / 60 分）', () {
      expect(
          DateTimeUtils.getDateTime('2020-01-01 24:00',
              format: 'yyyy-MM-dd HH:mm'),
          isNull);
      expect(
          DateTimeUtils.getDateTime('2020-01-01 23:60',
              format: 'yyyy-MM-dd HH:mm'),
          isNull);
    });

    test('字面量不匹配 → null（/ vs -）', () {
      expect(DateTimeUtils.getDateTime('2026/08/07', format: 'yyyy-MM-dd'),
          isNull);
    });

    test('尾随残余 → null', () {
      expect(
          DateTimeUtils.getDateTime('2026-08-07 09:30:05 extra',
              format: 'yyyy-MM-dd HH:mm:ss'),
          isNull);
    });

    test('输入不足 → null', () {
      expect(
          DateTimeUtils.getDateTime('2026-08', format: 'yyyy-MM-dd'), isNull);
    });

    test('无 format 回归：ISO 串仍走 tryParse', () {
      final dt = DateTimeUtils.getDateTime('2026-08-07T09:30:05');
      expect(dt, DateTime(2026, 8, 7, 9, 30, 5));
    });

    test('getDateMsByTimeStr 透传 format（同区一致）', () {
      expect(
          DateTimeUtils.getDateMsByTimeStr('2026-08-07 09:30:05',
              format: DateFormats.FULL),
          DateTime(2026, 8, 7, 9, 30, 5).millisecondsSinceEpoch);
    });
  });
}
