# datetime 四件吸收 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 从 blankj TimeUtils.java 吸收 4 组能力到 `DateTimeUtils`：时长精度拆解、按模式解析字符串、isAm/isPm、生肖/星座（全部纯新增，不动既有签名）。

**Architecture:** 全部落 `lib/datetime/date_utils.dart` 的 `DateTimeUtils` 静态类（设计已裁：不新建文件、不引 intl，手写 parser 与手写 `formatDate` 对称）。测试全部落既有 `test/datetime/date_time_utils_test.dart`。

**Tech Stack:** 纯 Dart，零新依赖；`flutter_test`。

**Spec:** `docs/superpowers/specs/2026-11-25-datetime-absorb-design.md`（已批准）

## Global Constraints

- 零新依赖：不引 intl，parser 手写。
- **实施者不执行任何 `git commit`**（宪法 §二覆盖 superpowers 默认的逐任务 commit 步骤；任务完成以勾选 checkbox 为准，评审包 = 工作区 diff，收尾提示需求方提交）。
- `dart analyze` 零 warning、`flutter test` 全绿为硬门（Task 5 统一跑全量，任务内跑目标文件）。
- 公开 API 带中文 Dartdoc；文件头 `@Author` 风格、import 分组头注释随既有文件。
- 既有测试文件内容零改动（行为面不变由其全绿证明）。
- 本任务收尾档：复写重构档（executing-plans inline + 批末终审，终审席最强模型档）。

## Review Focus

1. **millis 小于当前最粗单位时返回空串**（如 500ms @ precision 1 → `''`）——Java 原行为，文档写明。→ Task 1 测试 `precision 1 且不足 1 天 → 空串`。
2. **相邻数字 token 无分隔符**（`yyyyMMdd` ↔ `'20260807'`）贪婪吃位＋宽度上限截断必须正确。→ Task 4 测试 `yyyyMMdd 紧邻解析`。
3. **`yy` 世纪锚点**：固定 `2000 + value`（确定性，不随当前时间漂移）。→ Task 4 测试 `26-08-07 → 2026`。
4. **缺省字段锚点**：format 未含的字段取 1970/1/1/0（对齐 SimpleDateFormat 缺省）。→ Task 4 测试 `MM-dd → 1970-08-07`。
5. **units 长度错的 ArgumentError 先于 precision<=0 的 null**（配置错优先炸）。→ Task 1 测试 `units 长度 4 且 precision 0 → 仍抛 ArgumentError`。

---

### Task 1: formatFitTimeSpan（时长精度拆解）

**Files:**
- Modify: `lib/datetime/date_utils.dart`（插在 `_comFormat` 之后、`getWeekday` 之前，约 L139-141 之间）
- Test: `test/datetime/date_time_utils_test.dart`（新增 group）

**Interfaces:**
- Consumes: 无（独立新增）。
- Produces: `static String? formatFitTimeSpan(int millis, {int precision = 5, List<String>? units})`。

- [x] **Step 1: 写失败测试**（group `formatFitTimeSpan 时长精度拆解`）

```dart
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
  expect(DateTimeUtils.formatFitTimeSpan(93784005,
      units: ['d', 'h', 'm', 's', 'ms']), '1d2h3m4s5ms');
});
test('units 长度非 5 → ArgumentError', () {
  expect(() => DateTimeUtils.formatFitTimeSpan(1, units: ['d', 'h', 'm', 's']),
      throwsArgumentError);
});
test('units 长度错时即使 precision 0 也先抛 ArgumentError', () {
  expect(() => DateTimeUtils.formatFitTimeSpan(1,
      precision: 0, units: ['d', 'h', 'm', 's']), throwsArgumentError);
});
test('不足最粗单位返回空串（Java 对齐，文档写明）', () {
  expect(DateTimeUtils.formatFitTimeSpan(500, precision: 1), '');
});
```

- [x] **Step 2: 跑测试确认失败**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: FAIL（方法未定义）

- [x] **Step 3: 实现 `formatFitTimeSpan`**

语义（与 Java `millis2FitTimeSpan` 对齐，已逐条从 L1614-1633 核实）：
1. `units = units ?? const ['天','小时','分钟','秒','毫秒']`；先校验 `units.length == 5`，否则 `throw ArgumentError.value(units, 'units', '必须为 5 个单位（天/时/分/秒/毫秒）')`（对齐 `getBusinessDate` 显式抛错风格；先于 precision 判断）。
2. `precision <= 0` → return null；`precision = min(precision, 5)`。
3. `millis == 0` → `'0' + units[precision - 1]`。
4. `millis < 0` → 加 `-` 前缀，取绝对值继续。
5. 单位毫秒数 `unitLen = [86400000, 3600000, 60000, 1000, 1]`；循环 `i < precision`：`millis >= unitLen[i]` 时商入串、余数继续；零值单位跳过。
6. Dartdoc 注明：不足当前最粗单位时返回空串（Java 原行为）。

- [x] **Step 4: 跑测试确认通过**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: PASS（含既有用例）

---

### Task 2: isAm / isPm

**Files:**
- Modify: `lib/datetime/date_utils.dart`（插在 `getWeekdayByMs` 之后、`getDayOfYear` 之前，约 L190-192 之间）
- Test: `test/datetime/date_time_utils_test.dart`（新增 group）

**Interfaces:**
- Consumes: 无。
- Produces: `static bool isAm(DateTime dateTime)`、`static bool isPm(DateTime dateTime)`。

- [x] **Step 1: 写失败测试**（group `isAm / isPm`）

```dart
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
```

- [x] **Step 2: 跑测试确认失败**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: FAIL

- [x] **Step 3: 实现两方法**

`isAm` = `dateTime.hour < 12`；`isPm` = `dateTime.hour >= 12`（互相非补集文档语义：isPm 即 !isAm，两行便利方法）。

- [x] **Step 4: 跑测试确认通过**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: PASS

---

### Task 3: 生肖 / 星座

**Files:**
- Modify: `lib/datetime/date_utils.dart`（插在 `getBusinessDate` 之后、`nextYear` 之前，约 L737-739 之间）
- Test: `test/datetime/date_time_utils_test.dart`（新增 group）

**Interfaces:**
- Consumes: 无。
- Produces:
  - `static String getChineseZodiac(DateTime dateTime)`
  - `static String getChineseZodiacByYear(int year)`
  - `static String getZodiac(DateTime dateTime)`
  - `static String getZodiacByMonthDay(int month, int day)`

- [x] **Step 1: 写失败测试**（group `生肖 / 星座`）

```dart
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
  expect(() => DateTimeUtils.getZodiacByMonthDay(13, 1), throwsArgumentError);
  expect(() => DateTimeUtils.getZodiacByMonthDay(0, 1), throwsArgumentError);
  expect(() => DateTimeUtils.getZodiacByMonthDay(1, 0), throwsArgumentError);
  expect(() => DateTimeUtils.getZodiacByMonthDay(1, 32), throwsArgumentError);
});
```

- [x] **Step 2: 跑测试确认失败**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: FAIL

- [x] **Step 3: 实现四方法 + 两张私有表**

表值（从 TimeUtils.java L1484-1485 / L1541-1545 逐字核实，**含锚定测试证明**）：

```dart
static const List<String> _chineseZodiac = [
  '猴', '鸡', '狗', '猪', '鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊',
];
static const List<int> _zodiacFlag = [
  20, 19, 21, 21, 21, 22, 23, 23, 23, 24, 23, 22,
];
static const List<String> _zodiac = [
  '水瓶座', '双鱼座', '白羊座', '金牛座', '双子座', '巨蟹座',
  '狮子座', '处女座', '天秤座', '天蝎座', '射手座', '摩羯座',
];
```

- `getChineseZodiacByYear(year)` → `_chineseZodiac[year % 12]`（Dart `%` 对负年份恒非负，无 Java 越界问题）。
- `getChineseZodiac(dt)` → 委托 ByYear。
- `getZodiacByMonthDay(month, day)`：先校验 `month ∈ 1-12`、`day ∈ 1-31`，否则 `ArgumentError.value`；然后 `_zodiac[day >= _zodiacFlag[month - 1] ? month - 1 : (month + 10) % 12]`。
- `getZodiac(dt)` → 委托 ByMonthDay。
- Dartdoc 注明：生肖按公历年 `% 12` 粗判（不做立春节气切换，与 blankj 同口径）。

- [x] **Step 4: 跑测试确认通过**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: PASS

---

### Task 4: 按模式解析字符串（getDateTime + format 可选参）

**Files:**
- Modify: `lib/datetime/date_utils.dart`：
  - `getDateTime`（L14-24）签名加 `String? format` 可选参
  - `getDateMsByTimeStr`（L34-37）签名加 `String? format` 可选参并透传
  - 私有 `_parseByFormat` 插在 `getDateMsByTimeStr` 之后
- Test: `test/datetime/date_time_utils_test.dart`（新增 group；文件头补 `import 'package:cutils/datetime/data_formats.dart';`）

**Interfaces:**
- Consumes: 既有 `getDaysInMonth(int year, int monthNum)`（L669，闰年感知）。
- Produces: `getDateTime(String dateStr, {bool? isUtc, String? format})`、`getDateMsByTimeStr(String dateStr, {bool? isUtc, String? format})`——下游无参调用零变化。

- [x] **Step 1: 写失败测试**（group `按模式解析 getDateTime(format:)`）

```dart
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
  final dt = DateTimeUtils.getDateTime('2026-8-7 9:3:5',
      format: 'yyyy-M-d H:m:s');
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
  expect(DateTimeUtils.getDateTime('2020-01-01 24:00',
      format: 'yyyy-MM-dd HH:mm'), isNull);
  expect(DateTimeUtils.getDateTime('2020-01-01 23:60',
      format: 'yyyy-MM-dd HH:mm'), isNull);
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
  expect(DateTimeUtils.getDateTime('2026-08', format: 'yyyy-MM-dd'), isNull);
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
```

- [x] **Step 2: 跑测试确认失败**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: FAIL（`format` 参数不存在 → 编译错）

- [x] **Step 3: 实现**

`getDateTime`：`format == null` 时原样走既有 `tryParse` + `toUtc/toLocal` 分支（一行不动）；否则 `return _parseByFormat(dateStr, format, isUtc: isUtc);`。`getDateMsByTimeStr` 仅透传 `format`。

`_parseByFormat(String input, String format, {bool? isUtc})` 规则（token 集与 `formatDate` 完全一致）：
1. 左右指针扫 format；每个位置按**长 token 优先**尝试：`yyyy`、`yy`、`MM`、`dd`、`HH`、`mm`、`ss`、`SSS`、`M`、`d`、`H`、`m`、`s`、`S`；都不中则该字符按字面量精确匹配 input 对应字符，不等 → null。
2. 数字 token 贪婪吃 1..max 位数字（`yyyy`→4、`yy`→2、`MM/dd/HH/mm/ss`→2、`SSS/S`→3、`M/d/H/m/s`→2）；0 位数字 → null。
3. `yy` → `year = 2000 + value`（固定锚点，Dartdoc 写明）。
4. **显式范围校验**（防 DateTime 构造器静默归一化）：month 1-12、day ≥1 且 ≤ `getDaysInMonth(year, month)`、hour ≤23、minute ≤59、second ≤59、millisecond ≤999；违例 → null。
5. format 未含字段缺省：1970/1/1/0/0/0/0（Dartdoc 写明，对齐 SimpleDateFormat）。
6. 扫完 format 后 input 有残余 → null；input 提前耗尽 → null。
7. 构造：`isUtc == true` → `DateTime.utc(...)`；否则 `DateTime(...)`（local，含 `isUtc == null`）——日历字段直接构造，**不做** toUtc/toLocal 后转换。

- [x] **Step 4: 跑测试确认通过**

Run: `flutter test test/datetime/date_time_utils_test.dart`
Expected: PASS（既有用例同绿 = 无参行为不变的证明）

---

### Task 5: CHANGELOG + 全量验证收尾

**Files:**
- Modify: `CHANGELOG.md`（头部新增未发布段）
- Modify: `lib/datetime/date_utils.dart`（类头 description 一行补新能力）

**Interfaces:**
- Consumes: Task 1-4 全部产出。
- Produces: 交付态（无代码接口）。

- [x] **Step 1: CHANGELOG 头部插入未发布段（0.5.0 之上）**

```markdown
## 0.6.0（未发布）— 吸收 TimeUtils 四件能力（时长拆解 / 模式解析 / 上下午 / 生肖星座）

* feat: `DateTimeUtils.formatFitTimeSpan` —— 时长精度拆解（天/时/分/秒/毫秒，
  precision 截断与 clamp、零值单位跳过、负数前缀、自定义 units，
  长度非 5 抛 ArgumentError）
* feat: `DateTimeUtils.getDateTime` / `getDateMsByTimeStr` 新增可选 `format`
  参数 —— 按 `formatDate` 同款 token 集手写解析（字面量精确匹配、显式范围
  校验防 DateTime 静默归一化、`yy` 锚定 2000+、缺省字段 1970）；无参调用
  行为零变化
* feat: `DateTimeUtils.isAm` / `isPm`
* feat: `DateTimeUtils.getChineseZodiac(ByYear)` / `getZodiac(ByMonthDay)`
  —— 公历年粗判口径（不做立春节气）
```

- [x] **Step 2: 类头 description 补一句**（`格式化` 后追加 `时长精度拆解、按模式解析、上下午与生肖星座判定` 一类的概括，保持一行风格）。

- [x] **Step 3: 格式化 + 全量机械验证**

Run: `dart format lib/datetime/date_utils.dart test/datetime/date_time_utils_test.dart && dart analyze && flutter test`
Expected: format 无异动或仅本次改动文件；analyze `No issues found!`；test `All tests passed!`

- [x] **Step 4: 既有测试零改动确认**

Run: `git diff --stat test/` —— 除 `date_time_utils_test.dart` 外无其它测试文件变更（工作区可能存在会话前遗留改动，仅核对本任务未触碰其它测试）。
