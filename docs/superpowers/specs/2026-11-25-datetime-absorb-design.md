# datetime 域能吸收设计（TimeUtils.java → cutils）

- 日期：2026-11-25
- 状态：已批准（2026-11-25，需求方「继续」确认）
- 档位：复写重构（PROJECT.md §十二——有样可照、外部吸收、不动既有公开签名；executing-plans inline＋批末终审，实施者不 commit）
- 基准源：`~/Downloads/ai-code/TimeUtils.java`（blankj AndroidUtilCode）

## 意图与动因

库内 `lib/datetime/` 经逐项对比（见 2026-11-25 会话分析）存在 4 项真缺口；下游
（云店 SaaS 系）对时长展示、非 ISO 串解析有实际场景。全部**新增公开 API**，不动
既有签名，不触发破坏性升版（发版时升 0.6.0）。

## 目标 / 非目标 / 反目标

- 目标：吸收 ①时长精度拆解 ②按模式解析字符串 ③isAm/isPm ④生肖/星座，带测试
- 非目标：不吸收 getTimeSpan 系、±timeSpan 系、getFriendlyTimeSpanByNow、
  getValueByCalendarField、isUsingNetworkProvidedTime（理由见会话分析排除表）
- 反目标：照抄 Java 坏味道（-1 魔法数、DST 脆弱边界、`%tc` 怪回退）

## 约束

- 零新依赖（不引 intl；解析器手写，与手写 `formatDate` 对称）
- `dart analyze` 零 warning、`flutter test` 全绿为硬门
- 公开 API 带 Dartdoc（中文），文件头/注释风格随既有 `date_utils.dart`

## API 设计（落 [date_utils.dart](../../../lib/datetime/date_utils.dart) 的 `DateTimeUtils`）

1. **时长精度拆解**
   `static String? formatFitTimeSpan(int millis, {int precision = 5, List<String>? units})`
   - 语义与 Java 对齐：`precision<=0` 返回 null；clamp 到 5；`millis==0` 返回
     「0」＋最深单位；零值单位跳过；负数加 `-` 前缀
   - `units` 默认 `['天','小时','分钟','秒','毫秒']`，长度须为 5 否则
     `ArgumentError`（英文化预留，对齐 `getBusinessDate` 的显式抛错风格）

2. **按模式解析字符串**
   - `getDateTime(String dateStr, {bool? isUtc, String? format})` —— 既有方法
     **加可选命名参数**（§十安全面）；无 `format` 走 `tryParse` 行为不变，
     有 `format` 走新手写 parser
   - `getDateMsByTimeStr(...)` 同步透传 `format`
   - parser 支持与 `formatDate` 相同的 token 集：`yyyy/yy/MM/M/dd/d/HH/H/mm/m/ss/s/SSS/S`
     字面量精确匹配；解析失败返回 null（含尾随残余）
   - ⚠️ 实现约束：Dart `DateTime` 构造器对越界月/日**静默归一化**（`addMonths`
     正依赖此行为），parser 必须显式校验范围（月 1-12、日≤当月天数、时<24、
     分/秒<60），否则 `2020-13-40` 会静默变成 `2021-02-09`

3. **isAm / isPm**
   `static bool isAm(DateTime dateTime)` / `static bool isPm(DateTime dateTime)`
   —— `hour < 12` / `>= 12`，两行便利

4. **生肖 / 星座**
   - `static String getChineseZodiac(DateTime dateTime)` +
     `static String getChineseZodiacByYear(int year)`（表从「猴」起按 `year % 12`）
   - `static String getZodiac(DateTime dateTime)` +
     `static String getZodiacByMonthDay(int month, int day)`（边界表
     `ZODIAC_FLAGS = [20,19,21,21,21,22,23,23,23,24,23,22]`）
   - 中文输出；两张表以测试用例逐值锚定（非照抄——含边界日两侧用例）

## 方案取舍（Approaches）

| 选择点 | 候选 | 取舍 |
|---|---|---|
| 解析器实现 | intl `DateFormat.parse` / 手写 | **手写**：零依赖，与 formatDate 对称；intl 引入只为一个函数不值 |
| API 落位 | 扩 `DateTimeUtils`（现有文件）/ 新建 `zodiac_utils.dart` | **扩现有**：优先编辑现有文件；模块内聚 |
| 解析入口 | 新方法 `parseByFormat` / 扩 `getDateTime` 可选参 | **扩可选参**：`formatDate(dateTime, format:)` 已确立此形；无参行为不变由既有测试守护 |

## 受影响文件

- [date_utils.dart](../../../lib/datetime/date_utils.dart) —— 4 组新增 + 2 处可选参透传（纯 additive）
- [date_time_utils_test.dart](../../../test/datetime/date_time_utils_test.dart) —— 新增用例
- `CHANGELOG.md` —— 未发布段新增条目
- 导出面：`date_utils.dart` 经既有 barrel 生效，无需改 `cutils.dart`

## 验收标准

- `dart analyze` 零 warning；`flutter test` 全绿
- 新增用例覆盖：fitTimeSpan（零/负/clamp/自定义 units）、parser（逐 token、字面量、
  非法→null、归一化陷阱 `2020-13-40`→null）、isAm 边界（11/12 时）、生肖锚定年、
  星座边界日两侧、`getDateTime` 无 format 回归
- 既有测试全部不动仍绿（行为面零变更的证明）

## 风险与回退

- 风险：`getDateTime` 加参触碰热路径——无参分支原样走 `tryParse`，由既有测试守护
- 回退：纯 additive，revert 单文件即可
