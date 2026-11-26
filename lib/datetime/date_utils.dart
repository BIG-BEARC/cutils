import 'data_formats.dart';

/// * @Author: chuxiong
/// * @Created at: 23-07-2025 16:58
/// * @Email:
/// * description
/// 日期时间工具：格式化、时长精度拆解、按模式解析、上下午与生肖星座判定、
/// 星期 / 年内日序、闰年判定、今日 / 昨日 / 本周判定，
/// 以及按日 / 周 / 月 / 年的边界与步进计算。纯静态方法，无状态。
class DateTimeUtils {
  DateTimeUtils._();

  /// get DateTime By DateStr.
  /// 将字符串时间转化为DateTime
  ///
  /// 不传 [format] 时按 ISO 串走 `tryParse`（既有行为）；传 [format] 则走
  /// 模式解析（token 集与 [formatDate] 一致），失败返回 `null`。注意此处
  /// [format] 是**输入模式**（描述待解析串长什么样），与 [formatDateStr]
  /// 的同名参数（输出格式）语义相反。
  ///
  /// 模式解析口径（详见 [_parseByFormat]）：`yy` 锚定 `2000 + 值`；format
  /// 未含的字段缺省 1970/1/1 0:0:0.0；字段越界（月 1-12、日不超当月天数、
  /// 时 ≤23、分/秒 ≤59、毫秒 ≤999）返回 `null` 而非静默归一化；
  /// [isUtc] 为 `true` 时按 UTC 日历字段直接构造（不做时区转换）。
  static DateTime? getDateTime(String dateStr, {bool? isUtc, String? format}) {
    if (format != null) {
      return _parseByFormat(dateStr, format, isUtc: isUtc);
    }
    DateTime? dateTime = DateTime.tryParse(dateStr);
    if (isUtc != null) {
      if (isUtc) {
        dateTime = dateTime?.toUtc();
      } else {
        dateTime = dateTime?.toLocal();
      }
    }
    return dateTime;
  }

  /// get DateTime By Milliseconds.
  /// 将毫秒时间转化为DateTime
  static DateTime getDateTimeByMs(int ms, {bool isUtc = false}) {
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: isUtc);
  }

  /// get DateMilliseconds By DateStr.
  /// 将字符串时间转化为毫秒值
  ///
  /// 可选 [format] 语义与 [getDateTime] 一致（输入模式）：不传按 ISO 串
  /// `tryParse`，传入则按模式解析；解析失败返回 `null`。
  static int? getDateMsByTimeStr(String dateStr,
      {bool? isUtc, String? format}) {
    final DateTime? dateTime =
        getDateTime(dateStr, isUtc: isUtc, format: format);
    return dateTime?.millisecondsSinceEpoch;
  }

  /// 按 [format] 模式解析 [input] 为 [DateTime]，失败返回 `null`。
  ///
  /// token 集与 [formatDate] 一致：`yyyy/yy/MM/M/dd/d/HH/H/mm/m/ss/s/SSS/S`，
  /// 长 token 优先匹配；其余字符按字面量精确匹配（不等 → `null`）。数字
  /// token 贪婪吃位：`yyyy`→4、`SSS/S`→3、其余（含单字母）→2；一位都吃
  /// 不到 → `null`。`yy` 按世纪锚点解释为 `2000 + 值`。
  ///
  /// **显式范围校验**：月 1-12、日不超当月天数（闰年感知）、时 ≤23、
  /// 分/秒 ≤59、毫秒 ≤999——Dart `DateTime` 构造器对越界字段会静默归一化
  /// （如 `2020-13-40` 会变成 `2021-02-09`），这里必须先行拦截返回 `null`。
  ///
  /// format 未含的字段缺省 1970/1/1 0:0:0.0（对齐 SimpleDateFormat）；
  /// 解析完后输入有残余或提前耗尽均返回 `null`。[isUtc] 为 `true` 时直接
  /// 按 UTC 日历字段构造（不做 toUtc/toLocal 后转换）。
  ///
  /// 能力吸收自 blankj AndroidUtilCode TimeUtils 并按本库基线重写。
  static DateTime? _parseByFormat(String input, String format, {bool? isUtc}) {
    int year = 1970;
    int month = 1;
    int day = 1;
    int hour = 0;
    int minute = 0;
    int second = 0;
    int millisecond = 0;
    var pos = 0;

    /// 从 [pos] 起贪婪吃至多 [maxWidth] 位数字；一位都吃不到返回 `null`。
    int? readDigits(int maxWidth) {
      final int start = pos;
      int eaten = 0;
      while (pos < input.length &&
          eaten < maxWidth &&
          input.codeUnitAt(pos) >= 0x30 &&
          input.codeUnitAt(pos) <= 0x39) {
        pos++;
        eaten++;
      }
      return pos == start ? null : int.parse(input.substring(start, pos));
    }

    // 长 token 优先：yyyy 必须先于 yy，MM 等双字母必须先于单字母。
    const tokenWidths = [
      ('yyyy', 4),
      ('SSS', 3),
      ('yy', 2),
      ('MM', 2),
      ('dd', 2),
      ('HH', 2),
      ('mm', 2),
      ('ss', 2),
      ('M', 2),
      ('d', 2),
      ('H', 2),
      ('m', 2),
      ('s', 2),
      ('S', 3),
    ];

    var i = 0;
    while (i < format.length) {
      String? token;
      int maxWidth = 0;
      for (final entry in tokenWidths) {
        if (format.startsWith(entry.$1, i)) {
          token = entry.$1;
          maxWidth = entry.$2;
          break;
        }
      }
      if (token != null) {
        final int? value = readDigits(maxWidth);
        if (value == null) return null;
        if (token == 'yy') {
          year = 2000 + value;
        } else {
          switch (token[0]) {
            case 'y':
              year = value;
              break;
            case 'M':
              month = value;
              break;
            case 'd':
              day = value;
              break;
            case 'H':
              hour = value;
              break;
            case 'm':
              minute = value;
              break;
            case 's':
              second = value;
              break;
            case 'S':
              millisecond = value;
              break;
          }
        }
        i += token.length;
      } else {
        // 字面量：精确匹配单个字符（按 UTF-16 code unit，BMP 内等价字符比较）。
        if (pos >= input.length ||
            input.codeUnitAt(pos) != format.codeUnitAt(i)) {
          return null;
        }
        pos++;
        i++;
      }
    }
    if (pos != input.length) return null;

    if (month < 1 || month > 12) return null;
    if (day < 1 || day > getDaysInMonth(year, month)) return null;
    if (hour > 23 || minute > 59 || second > 59 || millisecond > 999) {
      return null;
    }

    if (isUtc == true) {
      return DateTime.utc(year, month, day, hour, minute, second, millisecond);
    }
    return DateTime(year, month, day, hour, minute, second, millisecond);
  }

  /// get Now Date Milliseconds.
  /// 获取当前毫秒值
  static int getNowDateMs() {
    return DateTime.now().millisecondsSinceEpoch;
  }

  /// get Now Date Str.(yyyy-MM-dd HH:mm:ss)
  ///  获取现在日期字符串，默认是：yyyy-MM-dd HH:mm:ss
  static String getNowDateStr() {
    return formatDate(DateTime.now());
  }

  /// 获取当前日期返回DateTime(utc)
  static DateTime getNowUtcDateTime() {
    return DateTime.now().toUtc();
  }

  /// 获取昨天日期返回DateTime。
  ///
  /// 按日历日回退（`DateTime(now.year, now.month, now.day - 1, ...)`），
  /// 由 DateTime 构造器跨月/年/DST 归一化，避免减固定 `24*60*60*1000` 毫秒在
  /// DST 边界（一天可能是 23/25 小时）造成的跨日错误。
  ///
  /// 可选 [now] 用于注入基准时刻（测试用），默认 [DateTime.now]。
  static DateTime getYesterday({DateTime? now}) {
    final n = now ?? DateTime.now();
    return _date(n.isUtc, n.year, n.month, n.day - 1, n.hour, n.minute,
        n.second, n.millisecond, n.microsecond);
  }

  /// format date by milliseconds.
  /// 格式化日期毫秒时间
  static String formatDateMs(int ms, {bool isUtc = false, String? format}) {
    return formatDate(getDateTimeByMs(ms, isUtc: isUtc), format: format);
  }

  /// 获取当前日期，返回指定格式
  static String getNowDateTimeFormat(String outFormat) {
    final formatResult = formatDate(DateTime.now(), format: outFormat);
    return formatResult;
  }

  /// 获取当前日期，返回指定格式
  static String getUtcDateTimeFormat(String outFormat) {
    final formatResult = formatDate(getNowUtcDateTime(), format: outFormat);
    return formatResult;
  }

  /// format date by date str.
  /// dateStr 日期字符串
  static String formatDateStr(String dateStr, {bool? isUtc, String? format}) {
    return formatDate(getDateTime(dateStr, isUtc: isUtc), format: format);
  }

  /// format date by DateTime.
  /// format 转换格式(已提供常用格式 DateFormats，可以自定义格式：'yyyy/MM/dd HH:mm:ss')
  /// 格式要求
  /// year -> yyyy/yy   month -> MM/M    day -> dd/d
  /// hour -> HH/H      minute -> mm/m   second -> ss/s
  static String formatDate(DateTime? dateTime, {String? format}) {
    if (dateTime == null) return '';
    format = format ?? DateFormats.FULL;
    if (format.contains('yy')) {
      final String year = dateTime.year.toString();
      if (format.contains('yyyy')) {
        format = format.replaceAll('yyyy', year);
      } else {
        format = format.replaceAll(
            'yy', year.substring(year.length - 2, year.length));
      }
    }

    format = _comFormat(dateTime.month, format, 'M', 'MM');
    format = _comFormat(dateTime.day, format, 'd', 'dd');
    format = _comFormat(dateTime.hour, format, 'H', 'HH');
    format = _comFormat(dateTime.minute, format, 'm', 'mm');
    format = _comFormat(dateTime.second, format, 's', 'ss');
    // Milliseconds: SSS must always be exactly 3 digits (005, 050, 123).
    if (format.contains('SSS')) {
      format = format.replaceAll(
          'SSS', dateTime.millisecond.toString().padLeft(3, '0'));
    } else if (format.contains('S')) {
      format = format.replaceAll('S', dateTime.millisecond.toString());
    }

    return format;
  }

  /// com format.
  static String _comFormat(
      int value, String format, String single, String full) {
    if (format.contains(single)) {
      if (format.contains(full)) {
        format =
            format.replaceAll(full, value < 10 ? '0$value' : value.toString());
      } else {
        format = format.replaceAll(single, value.toString());
      }
    }
    return format;
  }

  /// 将毫秒时长 [millis] 按天/时/分/秒/毫秒拆解为可读串。
  ///
  /// [precision] 为最多保留的单位级数（1=只到天，5=到毫秒），小于等于 0
  /// 返回 `null`，超过 5 收敛到 5。[units] 自定义单位文案（默认
  /// `['天','小时','分钟','秒','毫秒']`），长度必须为 5，否则抛
  /// [ArgumentError]（配置错误优先于 precision 判断暴露）。
  ///
  /// 语义对齐 blankj `millis2FitTimeSpan`：`millis == 0` 返回 `'0' +` 最深
  /// 单位；负数加 `-` 前缀；零值单位跳过（如 1 小时 5 秒不出现「0 分钟」）；
  /// **millis 小于当前 precision 下最粗单位时返回空串**（如 500 毫秒在
  /// `precision: 1` 下不足 1 天 → `''`，Java 原行为）。
  ///
  /// 能力吸收自 blankj AndroidUtilCode TimeUtils 并按本库基线重写。
  static String? formatFitTimeSpan(int millis,
      {int precision = 5, List<String>? units}) {
    const defaultUnits = ['天', '小时', '分钟', '秒', '毫秒'];
    final unitNames = units ?? defaultUnits;
    if (unitNames.length != 5) {
      throw ArgumentError.value(units, 'units', '必须为 5 个单位（天/时/分/秒/毫秒）');
    }
    if (precision <= 0) return null;
    if (precision > 5) precision = 5;

    if (millis == 0) return '0${unitNames[precision - 1]}';

    final StringBuffer sb = StringBuffer();
    if (millis < 0) {
      sb.write('-');
      millis = -millis;
    }

    const unitLen = [86400000, 3600000, 60000, 1000, 1];
    for (int i = 0; i < precision; i++) {
      if (millis >= unitLen[i]) {
        final int mode = millis ~/ unitLen[i];
        millis -= mode * unitLen[i];
        sb.write('$mode${unitNames[i]}');
      }
    }
    return sb.toString();
  }

  /// get WeekDay.
  /// dateTime
  /// isUtc
  /// languageCode zh or en
  /// short
  static String getWeekday(DateTime? dateTime,
      {String languageCode = 'en', bool short = false}) {
    if (dateTime == null) return '';
    String weekday = '';
    switch (dateTime.weekday) {
      case 1:
        weekday = languageCode == 'zh' ? '星期一' : 'Monday';
        break;
      case 2:
        weekday = languageCode == 'zh' ? '星期二' : 'Tuesday';
        break;
      case 3:
        weekday = languageCode == 'zh' ? '星期三' : 'Wednesday';
        break;
      case 4:
        weekday = languageCode == 'zh' ? '星期四' : 'Thursday';
        break;
      case 5:
        weekday = languageCode == 'zh' ? '星期五' : 'Friday';
        break;
      case 6:
        weekday = languageCode == 'zh' ? '星期六' : 'Saturday';
        break;
      case 7:
        weekday = languageCode == 'zh' ? '星期日' : 'Sunday';
        break;
      default:
        break;
    }
    return languageCode == 'zh'
        ? (short ? weekday.replaceAll('星期', '周') : weekday)
        : weekday.substring(0, short ? 3 : weekday.length);
  }

  /// get WeekDay By Milliseconds.
  /// 获取毫秒值对应是星期几
  static String getWeekdayByMs(
    int milliseconds, {
    bool isUtc = false,
    String languageCode = 'en',
    bool short = false,
  }) {
    final DateTime dateTime = getDateTimeByMs(milliseconds, isUtc: isUtc);
    return getWeekday(dateTime, languageCode: languageCode, short: short);
  }

  /// 是否上午（小时 < 12；12 点整起算下午）。
  static bool isAm(DateTime dateTime) => dateTime.hour < 12;

  /// 是否下午（小时 >= 12；与 [isAm] 互补，即 `!isAm(dateTime)`）。
  static bool isPm(DateTime dateTime) => dateTime.hour >= 12;

  /// get day of year.
  /// 在今年的第几天.
  ///
  /// 用 `DateTime(year, i+1, 0).day` 取各月最后一天（自动按 [dateTime.year]
  /// 判定闰年），不再依赖全局可变的 `MONTH_DAY` 表。
  static int getDayOfYear(DateTime dateTime) {
    final int year = dateTime.year;
    final int month = dateTime.month;
    int days = dateTime.day;
    for (int i = 1; i < month; i++) {
      // DateTime(year, i+1, 0) 是 i 月的最后一天（day=0 回退到上月末日）。
      days = days + DateTime(year, i + 1, 0).day;
    }
    return days;
  }

  /// get day of year.
  /// 在今年的第几天.
  static int getDayOfYearByMs(int ms, {bool isUtc = false}) {
    return getDayOfYear(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: isUtc));
  }

  /// is today.
  /// 是否是当天.
  ///
  /// 只有 [null] 表示缺失值；epoch 0（1970-01-01）是合法时间戳，不再被
  /// `== 0` 守卫误判为"无值"。
  static bool isToday(int? milliseconds, {bool isUtc = false, int? locMs}) {
    if (milliseconds == null) return false;
    final DateTime old =
        DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: isUtc);
    DateTime now;
    if (locMs != null) {
      now = getDateTimeByMs(locMs, isUtc: isUtc);
    } else {
      now = isUtc ? DateTime.now().toUtc() : DateTime.now().toLocal();
    }
    return old.year == now.year && old.month == now.month && old.day == now.day;
  }

  /// is yesterday by dateTime.
  /// 是否是昨天.
  ///
  /// 两边按同一时区归一化（[isUtc]）后再比日历日，避免 UTC/local 混用。
  static bool isYesterday(DateTime dateTime, DateTime locDateTime) {
    if (yearIsEqual(dateTime, locDateTime)) {
      final int spDay = getDayOfYear(locDateTime) - getDayOfYear(dateTime);
      return spDay == 1;
    } else {
      return ((locDateTime.year - dateTime.year == 1) &&
          dateTime.month == 12 &&
          locDateTime.month == 1 &&
          dateTime.day == 31 &&
          locDateTime.day == 1);
    }
  }

  /// is yesterday by millis.
  /// 是否是昨天.
  static bool isYesterdayByMs(int ms, int locMs, {bool isUtc = false}) {
    return isYesterday(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: isUtc),
        DateTime.fromMillisecondsSinceEpoch(locMs, isUtc: isUtc));
  }

  /// is Week.
  /// 是否是本周.
  ///
  /// 只有 [null] 表示缺失值；epoch 0 及负时间戳是合法值，不再被 `<= 0`
  /// 守卫误判。
  static bool isWeek(int? ms, {bool isUtc = false, int? locMs}) {
    if (ms == null) {
      return false;
    }
    final DateTime old0 = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: isUtc);
    DateTime now0;
    if (locMs != null) {
      now0 = getDateTimeByMs(locMs, isUtc: isUtc);
    } else {
      now0 = isUtc ? DateTime.now().toUtc() : DateTime.now().toLocal();
    }

    final DateTime old =
        now0.millisecondsSinceEpoch > old0.millisecondsSinceEpoch ? old0 : now0;
    final DateTime now =
        now0.millisecondsSinceEpoch > old0.millisecondsSinceEpoch ? now0 : old0;
    return (now.weekday >= old.weekday) &&
        (now.millisecondsSinceEpoch - old.millisecondsSinceEpoch <=
            7 * 24 * 60 * 60 * 1000);
  }

  /// year is equal.
  /// 是否同年.
  static bool yearIsEqual(DateTime dateTime, DateTime locDateTime) {
    return dateTime.year == locDateTime.year;
  }

  /// year is equal.
  /// 是否同年.
  static bool yearIsEqualByMs(int ms, int locMs, {bool isUtc = false}) {
    return yearIsEqual(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: isUtc),
        DateTime.fromMillisecondsSinceEpoch(locMs, isUtc: isUtc));
  }

  /// Return whether it is leap year.
  /// 是否是闰年
  static bool isLeapYear(DateTime dateTime) {
    return isLeapYearByYear(dateTime.year);
  }

  /// Return whether it is leap year.
  /// 是否是闰年
  static bool isLeapYearByMilliseconds(int milliseconds) {
    final dateTime = getDateTimeByMs(milliseconds);
    return isLeapYearByYear(dateTime.year);
  }

  /// Return whether it is leap year.
  /// 是否是闰年
  static bool isLeapYearByYear(int year) {
    return year % 4 == 0 && year % 100 != 0 || year % 400 == 0;
  }

  ///判断a和b两个时间是否是同一天
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Returns same date in the next month as a [DateTime].
  ///
  /// 与 [nextDay]/[previousDay]/[nextYear]/[previousYear] 保持一致返回
  /// [DateTime]。月末溢出时按下月末日收敛（委托 [addMonths]，例如 1-31 → 2-28）。
  ///
  /// BREAKING: 旧实现返回 `int`（仅月份编号 1-12）。如需旧的月份编号请用
  /// `date.month == 12 ? 1 : date.month + 1`。
  static DateTime nextMonth(DateTime date) => addMonths(date, 1);

  /// Returns [DateTime] for the beginning of the day (00:00:00).
  ///
  /// (2020, 4, 9, 16, 50) -> (2020, 4, 9, 0, 0)
  static DateTime startOfDay(DateTime dateTime) =>
      _date(dateTime.isUtc, dateTime.year, dateTime.month, dateTime.day);

  /// Returns [DateTime] for the beginning of the next day (00:00:00).
  ///
  /// (2020, 4, 9, 16, 50) -> (2020, 4, 10, 0, 0)
  static DateTime startOfNextDay(DateTime dateTime) =>
      _date(dateTime.isUtc, dateTime.year, dateTime.month, dateTime.day + 1);

  /// Returns [DateTime] for the beginning of today (00:00:00).
  static DateTime startOfToday() => startOfDay(DateTime.now());

  /// Creates a copy of [date] but with time replaced with the new values.
  static DateTime setTime(DateTime date, int hours, int minutes,
          [int seconds = 0, int milliseconds = 0, int microseconds = 0]) =>
      _date(date.isUtc, date.year, date.month, date.day, hours, minutes,
          seconds, milliseconds, microseconds);

  /// Creates a copy of [date] but with the given fields
  /// replaced with the new values.
  static DateTime copyWith(DateTime date,
          {int? year,
          int? month,
          int? day,
          int? hour,
          int? minute,
          int? second,
          int? millisecond,
          int? microsecond}) =>
      _date(
          date.isUtc,
          year ?? date.year,
          month ?? date.month,
          day ?? date.day,
          hour ?? date.hour,
          minute ?? date.minute,
          second ?? date.second,
          millisecond ?? date.millisecond,
          microsecond ?? date.microsecond);

  /// Returns the [DateTime] resulting from adding the given number
  /// of months to this [DateTime].
  ///
  /// The result is computed by incrementing the month parts of this
  /// [DateTime] by months months, and, if required, adjusting the day part
  /// of the resulting date downwards to the last day of the resulting month.
  ///
  /// For example:
  /// (2020, 12, 31) -> add 2 months -> (2021, 2, 28).
  /// (2020, 12, 31) -> add 1 month -> (2021, 1, 31).
  static DateTime addMonths(DateTime date, int months) {
    var res = copyWith(date, month: date.month + months);
    if (date.day != res.day) res = copyWith(res, day: 0);
    return res;
  }

  /// Returns week number in year.
  ///
  /// The first week of the year is the week that contains
  /// 4 or more days of that year (='First 4-day week').
  ///
  /// So if week contains less than 4 days - it's in another year.
  ///
  /// The highest week number in a year is either 52 or 53.
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  static int getWeekNumber(DateTime date,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    if (isWeekInYear(date, date.year, firstWeekday)) {
      final startOfTheFirstWeek =
          firstDayOfFirstWeek(date.year, firstWeekday: firstWeekday);
      final diffInDays = getDaysDifference(date, startOfTheFirstWeek);
      return (diffInDays / DateTime.daysPerWeek).floor() + 1;
    } else if (date.month == DateTime.december) {
      // first of the next year
      return 1;
    } else {
      // last of the previous year —— 保持与 [date] 相同时区，避免 UTC/local 混用。
      return getWeekNumber(
          _date(date.isUtc, date.year - 1, DateTime.december, 31),
          firstWeekday: firstWeekday);
    }
  }

  /// Returns number of the last week in [year].
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  ///
  /// See [getWeekNumber].
  static int getLastWeekNumber(int year, {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    final start = firstDayOfFirstWeek(year, firstWeekday: firstWeekday);
    final end = firstDayOfWeek(DateTime(year, DateTime.december, 31),
        firstWeekday: firstWeekday);
    final diffInDays = getDaysDifference(end, start);
    var res = diffInDays ~/ DateTime.daysPerWeek;
    if (isWeekInYear(end, year, firstWeekday)) res++;
    return res;
  }

  /// Returns number of the day in week (starting with 1).
  ///
  /// Difference from [DateTime.weekday] is that
  /// you can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  ///
  static int getDayNumberInWeek(DateTime date,
      {int firstWeekday = DateTime.monday}) {
    var res = date.weekday - (firstWeekday) + 1;
    if (res <= 0) res += DateTime.daysPerWeek;

    return res;
  }

  /// Returns number of the day in year.
  ///
  /// Starting with 1.
  static int getDayNumberInYear(DateTime date) {
    final firstDayOfYear = DateTime(date.year, DateTime.january, 1);
    return getDaysDifference(date, firstDayOfYear) + 1;
  }

  /// Returns the number of days in a given year.
  static int getDaysInYear(int year) {
    final lastDayOfYear = DateTime(year, DateTime.december, 31);
    return getDayNumberInYear(lastDayOfYear);
  }

  /// Returns count of days between two dates.
  ///
  /// Time will be ignored, so for the dates
  /// (2020, 11, 18, 16, 50) and (2020, 11, 19, 10, 00)
  /// result will be 1.
  ///
  /// Use this method for count days instead of
  /// `a.difference(b).inDays`, since it can return
  /// some unexpected result, because of daylight saving hour.
  static int getDaysDifference(DateTime a, DateTime b) {
    final straight = a.isBefore(b);
    final start = startOfDay(straight ? a : b);
    final end = startOfDay(straight ? b : a).add(const Duration(hours: 12));
    final diff = end.difference(start);
    return diff.inHours ~/ 24;
  }

  /// Checks if [day] is in the first day of a week.
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  static bool isFirstDayOfWeek(DateTime day,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    return isSameDay(firstDayOfWeek(day, firstWeekday: firstWeekday), day);
  }

  /// Checks if [day] is in the last day of a week.
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday],
  /// so the last day will be [DateTime.sunday].
  static bool isLastDayOfWeek(DateTime day,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    return isSameDay(lastDayOfWeek(day, firstWeekday: firstWeekday), day);
  }

  /// Checks if [day] is in the first day of a month.
  static bool isFirstDayOfMonth(DateTime day) {
    return day.day == 1;
  }

  /// Checks if [day] is in the last day of a month.
  static bool isLastDayOfMonth(DateTime day) {
    return nextDay(day).month != day.month;
  }

  /// Returns start of the first day of the week for specified [dateTime].
  ///
  /// For example: (2020, 4, 9, 15, 16) -> (2020, 4, 6, 0, 0, 0, 0).
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  static DateTime firstDayOfWeek(DateTime dateTime,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    var days = dateTime.weekday - (firstWeekday);
    if (days < 0) days += DateTime.daysPerWeek;

    return _date(
        dateTime.isUtc, dateTime.year, dateTime.month, dateTime.day - days);
  }

  /// Returns start of the first day of the first week in [year].
  ///
  /// For example: (2020, 4, 9, 15, 16) -> (2019, 12, 30, 0, 0, 0, 0).
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday].
  ///
  /// See [getWeekNumber].
  static DateTime firstDayOfFirstWeek(int year,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    final startOfYear = DateTime(year);
    return isWeekInYear(startOfYear, year, firstWeekday)
        ? firstDayOfWeek(startOfYear, firstWeekday: firstWeekday)
        : firstDayOfNextWeek(startOfYear, firstWeekday: firstWeekday);
  }

  /// Returns start of the first day of the next week for specified [dateTime].
  ///
  /// For example: (2020, 4, 9, 15, 16) -> (2020, 4, 13, 0, 0, 0, 0).
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  /// By default it's [DateTime.monday].
  static DateTime firstDayOfNextWeek(DateTime dateTime,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    var days = dateTime.weekday - (firstWeekday);
    if (days >= 0) days -= DateTime.daysPerWeek;
    return _date(
        dateTime.isUtc, dateTime.year, dateTime.month, dateTime.day - days);
  }

  /// Returns start of the last day of the week for specified [dateTime].
  ///
  /// For example: (2020, 4, 9, 15, 16) -> (2020, 4, 12, 0, 0, 0, 0).
  ///
  /// You can define first weekday (Monday, Sunday or Saturday) with
  /// parameter [firstWeekday]. It should be one of the constant values
  /// [DateTime.monday], ..., [DateTime.sunday].
  ///
  /// By default it's [DateTime.monday],
  /// so the last day will be [DateTime.sunday].
  static DateTime lastDayOfWeek(DateTime dateTime,
      {int firstWeekday = DateTime.monday}) {
    assert(firstWeekday > 0 && firstWeekday < 8);

    var days = (firstWeekday) - 1 - dateTime.weekday;
    if (days < 0) days += DateTime.daysPerWeek;

    return _date(
        dateTime.isUtc, dateTime.year, dateTime.month, dateTime.day + days);
  }

  /// Returns [DateTime] that represents a beginning
  /// of the first day of the month containing [date].
  ///
  /// Example: (2020, 4, 9, 15, 16) -> (2020, 4, 1, 0, 0, 0, 0).
  static DateTime firstDayOfMonth(DateTime date) {
    return _date(date.isUtc, date.year, date.month);
  }

  /// Returns [DateTime] that represents a beginning
  /// of the first day of the next month.
  ///
  /// Example: (2020, 4, 9, 15, 16) -> (2020, 5, 1, 0, 0, 0, 0).
  static DateTime firstDayOfNextMonth(DateTime dateTime) {
    final month = dateTime.month;
    final year = dateTime.year;
    final nextMonthStart = (month < DateTime.monthsPerYear)
        ? _date(dateTime.isUtc, year, month + 1, 1)
        : _date(dateTime.isUtc, year + 1, 1, 1);
    return nextMonthStart;
  }

  /// Returns [DateTime] that represents a beginning
  /// of the last day of the month containing [date].
  ///
  /// Example: (2020, 4, 9, 15, 16) -> (2020, 4, 30, 0, 0, 0, 0).
  static DateTime lastDayOfMonth(DateTime dateTime) {
    return previousDay(firstDayOfNextMonth(dateTime));
  }

  /// Returns [DateTime] that represents a beginning
  /// of the first day of the year containing [date].
  ///
  /// Example: (2020, 3, 9, 15, 16) -> (2020, 1, 1, 0, 0, 0, 0).
  static DateTime firstDayOfYear(DateTime dateTime) {
    return _date(dateTime.isUtc, dateTime.year, 1, 1);
  }

  /// Returns [DateTime] that represents a beginning
  /// of the first day of the next year.
  ///
  /// Example: (2020, 3, 9, 15, 16) -> (2021, 1, 1, 0, 0, 0, 0).
  static DateTime firstDayOfNextYear(DateTime dateTime) {
    return _date(dateTime.isUtc, dateTime.year + 1, 1, 1);
  }

  /// Returns [DateTime] that represents a beginning
  /// of the last day of the year containing [date].
  ///
  /// Example: (2020, 4, 9, 15, 16) -> (2020, 12, 31, 0, 0, 0, 0).
  static DateTime lastDayOfYear(DateTime dateTime) {
    return _date(dateTime.isUtc, dateTime.year, DateTime.december, 31);
  }

  /// Проверяет является ли заданная дата текущей.
  static bool isCurrentDate(DateTime date) {
    final now = DateTime.now();
    return isSameDay(date, now);
  }

  /// Returns number of days in the [month] of the [year].
  static int getDaysInMonth(int year, int monthNum) {
    assert(monthNum > 0);
    assert(monthNum <= 12);
    return DateTime(year, monthNum + 1, 0).day;
  }

  /// Returns same time in the next day.
  static DateTime nextDay(DateTime d) {
    return copyWith(d, day: d.day + 1);
  }

  /// Returns same time in the previous day.
  static DateTime previousDay(DateTime d) {
    return copyWith(d, day: d.day - 1);
  }

  /// 营业日归属：按日切线 [cutoffTime] 把结账时刻 [checkoutTime] 归属到
  /// 所属营业日的锚点时刻。
  ///
  /// 规则：[checkoutTime] 晚于等于当天 [cutoffTime]（`"HH:mm:ss"`）时归属
  /// 当天，否则归属前一天；返回值为**归属日的 [cutoffTime] 时刻**（而非日界
  /// 00:00），调用方可直接取其年月日作为营业日、或整体作为营业时间戳。
  /// 未提供 [cutoffTime] 时原样返回 [checkoutTime]（无日切概念）。
  ///
  /// [cutoffTime] 必须是三段数字（`0 <= hour <= 23`、`0 <= minute <= 59`、
  /// `0 <= second <= 59`），否则抛 [ArgumentError]——不静默回退原值，
  /// 调用方应 try-catch 或预先校验配置。
  ///
  /// 提供了 [cutoffTime] 时，[checkoutTime] 若为 UTC 时间会先按本地时区
  /// 折算（日切线语义是本地墙钟时间）；未提供时原样返回、不做折算。
  ///
  /// 能力吸收自 saas_pos 收银端营业日归属逻辑并按本库基线重写。
  ///
  /// example:
  /// ```dart
  /// // 日切线 04:00：10 月 12 日凌晨 3 点的结账归属 10 月 11 日
  /// DateTimeUtils.getBusinessDate(
  ///   checkoutTime: DateTime(2026, 10, 12, 3),
  ///   cutoffTime: '04:00:00',
  /// ); // DateTime(2026, 10, 11, 4, 0, 0)
  /// ```
  static DateTime getBusinessDate({
    required DateTime checkoutTime,
    String? cutoffTime,
  }) {
    if (cutoffTime == null) return checkoutTime;
    // UTC 输入按本地时区折算后再比对年月日——日切线语义是"本地墙钟时间"
    // 的 04:00，直接拿 UTC 的 year/month/day 比对会在时区偏移下归错营业日。
    final checkout = checkoutTime.toLocal();
    final parts = cutoffTime.split(':');
    if (parts.length != 3) {
      throw ArgumentError.value(
          cutoffTime, 'cutoffTime', '必须是 "HH:mm:ss" 三段格式');
    }
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final s = int.tryParse(parts[2]);
    if (h == null ||
        m == null ||
        s == null ||
        h < 0 ||
        h > 23 ||
        m < 0 ||
        m > 59 ||
        s < 0 ||
        s > 59) {
      throw ArgumentError.value(cutoffTime, 'cutoffTime', '段值非法');
    }
    final cutoffToday =
        DateTime(checkout.year, checkout.month, checkout.day, h, m, s);
    if (!checkout.isBefore(cutoffToday)) {
      return cutoffToday;
    }
    return previousDay(cutoffToday);
  }

  /// 生肖表：从「猴」起按 `年份 % 12` 索引（`year % 12 == 0` 为猴年，如 1908 / 2016）。
  static const List<String> _chineseZodiac = [
    '猴',
    '鸡',
    '狗',
    '猪',
    '鼠',
    '牛',
    '虎',
    '兔',
    '龙',
    '蛇',
    '马',
    '羊',
  ];

  /// 星座边界日：各月切换到当月星座的最小日（1 月 20 日起为水瓶座）。
  static const List<int> _zodiacFlag = [
    20,
    19,
    21,
    21,
    21,
    22,
    23,
    23,
    23,
    24,
    23,
    22,
  ];

  /// 星座表：与 [_zodiacFlag] 同序（1 月起）。
  static const List<String> _zodiac = [
    '水瓶座',
    '双鱼座',
    '白羊座',
    '金牛座',
    '双子座',
    '巨蟹座',
    '狮子座',
    '处女座',
    '天秤座',
    '天蝎座',
    '射手座',
    '摩羯座',
  ];

  /// 生肖：按公历年粗判（`年份 % 12`，从「猴」起）。
  ///
  /// 不做立春节气切换（与 blankj 同口径）——1 月出生的农历「属相未换」
  /// 场景不在此工具的判定范围内。
  static String getChineseZodiac(DateTime dateTime) =>
      getChineseZodiacByYear(dateTime.year);

  /// 生肖：按公历年份 [year] 粗判（`year % 12`，从「猴」起）。
  ///
  /// Java 的 `%` 对负年份会得负下标（越界抛错），Dart 的 `%` 结果恒非负，
  /// 故此处无需对负年份做取正处理。
  static String getChineseZodiacByYear(int year) => _chineseZodiac[year % 12];

  /// 星座：按 [dateTime] 的月日判定（公历）。
  static String getZodiac(DateTime dateTime) =>
      getZodiacByMonthDay(dateTime.month, dateTime.day);

  /// 星座：按公历 [month] 月 [day] 日判定。
  ///
  /// [month] 须在 1-12、[day] 须在 1-31，否则抛 [ArgumentError]
  /// （对齐 [getBusinessDate] 的显式抛错风格）。
  static String getZodiacByMonthDay(int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) {
      throw ArgumentError.value(
          'month=$month, day=$day', 'month/day', 'month 须 1-12，day 须 1-31');
    }
    return _zodiac[
        day >= _zodiacFlag[month - 1] ? month - 1 : (month + 10) % 12];
  }

  /// Returns same date in the next year.
  static DateTime nextYear(DateTime d) {
    return _date(d.isUtc, d.year + 1, d.month, d.day);
  }

  /// Returns same date in the previous year.
  static DateTime previousYear(DateTime d) {
    return _date(d.isUtc, d.year - 1, d.month, d.day);
  }

  /// Returns an iterable of [DateTime] with 1 day step in given range.
  ///
  /// [start] is the start of the rande, inclusive.
  /// [end] is the end of the range, exclusive.
  ///
  /// If [start] equals [end], than [start] still will be included in interbale.
  /// If [start] less than [end], than empty interable will be returned.
  ///
  /// [DateTime] in result uses [start] timezone.
  static Iterable<DateTime> generateWithDayStep(
      DateTime start, DateTime end) sync* {
    if (end.isBefore(start)) return;

    var date = start;
    do {
      yield date;
      date = nextDay(date);
    } while (date.isBefore(end));
  }

  /// Checks if week, that contains [date] is in [year].
  static bool isWeekInYear(DateTime date, int year, int firstWeekday) {
    const requiredDaysInYear = 4;
    final startWeekDate = firstDayOfWeek(date, firstWeekday: firstWeekday);
    final endWeekDate = lastDayOfWeek(date, firstWeekday: firstWeekday);

    if (startWeekDate.year == year && endWeekDate.year == year) {
      return true;
    } else if (endWeekDate.year == year) {
      final startYearDate = DateTime(year, DateTime.january, 1);
      final daysInPrevYear = getDaysDifference(startYearDate, startWeekDate);
      return daysInPrevYear < requiredDaysInYear;
    } else if (startWeekDate.year == year) {
      final startNextYearDate = DateTime(year + 1, DateTime.january, 1);
      final daysInNextYear =
          getDaysDifference(endWeekDate, startNextYearDate) + 1;
      return daysInNextYear < requiredDaysInYear;
    } else {
      return false;
    }
  }

  static DateTime _date(bool utc, int year,
          [int month = 1,
          int day = 1,
          int hour = 0,
          int minute = 0,
          int second = 0,
          int millisecond = 0,
          int microsecond = 0]) =>
      utc
          ? DateTime.utc(
              year, month, day, hour, minute, second, millisecond, microsecond)
          : DateTime(
              year, month, day, hour, minute, second, millisecond, microsecond);
}
