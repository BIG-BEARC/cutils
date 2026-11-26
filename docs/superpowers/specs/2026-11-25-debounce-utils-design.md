# 方案：防抖节流工具 DebounceUtils（复写档）

> 状态：**已实施**（2026-11-25）。需求 Gate 已过（双件＋暂不动版本）；v1 经
> 隔离子代理评审（12 发现：4 🟡 ＋ 8 🟢，无 🔴），需求方同日裁决全部采纳
> （PR1 trim 口径 / PR3 命名 canRun / PR2 已机械消解 / 其余批量并入），
> v2 即实施版。TDD 落地：22 用例全绿、dart analyze 零告警；批末终审
> （隔离子代理）有条件通过——R1/R2 应改与 R3-R6 建议已修复，R7 保持中文、
> R8 标题改宽＋状态翻转（本行），裁决已回填 `.review-ledger`。

## 一、背景与已裁事项

需求：Flutter 按钮/搜索场景缺防抖手段，SDK 无内建（framework grep 零公开类，
官方姿态为手写 Timer），生态包会给下游引入传递依赖——按「能力吸收、复写」自建。

需求 Gate 裁决（2026-11-25）：

- **能力范围 = 双件**：防连点 throttle（前沿触发）＋ 输入 debounce（尾沿触发），
  纯 Dart 零新依赖。Widget 包装、in-flight 防重入**明确排除**（可另批做）。
- **版本策略 = 暂不动版本**：pubspec 留 0.5.0，CHANGELOG 记入「未发布」节，
  发版时再并。
- 值去重不做（`Stream.distinct()` SDK 内建，包装无增益）。

## 二、参照物（本会话逐行读过）

### 2.1 Blankj AndroidUtilCode `DebouncingUtils.java`（throttle 语义源）

核心逻辑（master，WebFetch 逐字核对）：

```java
public static boolean isValid(@NonNull String key, final long duration) {
    if (TextUtils.isEmpty(key)) throw new IllegalArgumentException("The key is null.");
    if (duration < 0) throw new IllegalArgumentException("The duration is less than 0.");
    long curTime = SystemClock.elapsedRealtime();
    clearIfNecessary(curTime);            // map ≥ 64 时懒清扫过期项
    Long validTime = KEY_MILLIS_MAP.get(key);
    if (validTime == null || curTime >= validTime) {
        KEY_MILLIS_MAP.put(key, curTime + duration);
        return true;                       // 首次/窗口过期：放行并锁窗
    }
    return false;                          // 窗口内：拒绝
}
```

语义要点：per-key、前沿触发（首点立即生效）、默认 1000ms、单调钟
（elapsedRealtime）、map 容量 64 懒清扫、空 key / 负时长抛 IllegalArgumentException。

### 2.2 Flutter 官方示例 `autocomplete.3.dart`（debounce 语义源）

`/Users/chuxiong/fvm/default/examples/api/lib/material/autocomplete/autocomplete.3.dart:125-140`：
闭包内持 `_DebounceTimer`，重复调用先 cancel 再重设，静默期满执行最后一次
（尾沿触发、以最后一次调用计时）。

### 2.3 仓库内同源先例

`lib/log_collector/view/log_viewer_panel.dart:137-147` 私有 `_scheduleThrottledReload`
——Timer 式丢弃节流（首个事件启动 200ms 单发 Timer，窗口内后续丢弃）。
与 `canRun` 的关系：**锁窗机制相同**（Timer 在 map/字段即锁，到期自清），
**触发时机相反**——面板是尾沿（到期才执行重载），`canRun` 是前沿（首调立即
放行、后续丢弃），不能笼统称「同款节流」。
fakeAsync 直调先例：`test/datetime/timer_util_wave_f_test.dart:15`、
`test/datetime/wave_c1_timer_test.dart:14`（`fakeAsync(...)` 直用，非 testWidgets
pump 形态；`test/log_collector/log_viewer_panel_test.dart:187` 系 testWidgets 先例）。

## 三、API 设计

### 3.1 载体形态：实例类 ＋ 顶层单例（已裁，备选见 §3.5）

README「API 风格」明示分类法：**有状态 = 实例单例**（spUtil / logCollector /
eventBus / netUtil）。本工具持有 Timer 状态，按仓库法走实例形态：

```dart
class DebounceUtils { /* 实例字段持 Timer map */ }
/// 顶层单例（与 spUtil / netUtil 同族命名）。
final debounceUtil = DebounceUtils();
```

调用点：`if (!debounceUtil.canRun('login')) return;` —— 与 Blankj 静态形态
同为一行，语义直译不损失。实例形态额外允许页面自建作用域实例
（`final _debounce = DebounceUtils()`）。

### 3.2 公开面（4 方法，全部签名即冻结面）

```dart
/// 防连点门（throttle，前沿触发）——询问即锁窗。
/// 本次调用可执行则返回 true，并同时锁定 [duration] 冷却窗口；窗口内
/// 同 key 后续调用返回 false；窗口到期自动解锁，下次调用重新放行。
/// 不同 key 互不影响。默认 1000ms（对齐 Blankj master 的
/// `DEBOUNCING_DEFAULT_VALUE = 1000`，2026-11-25 抓取核实）。
/// key 为全局命名空间：跨页面共享，同 key 不同场景会互斥——取名建议
/// 带场景前缀（如 `'login-submit'`）。
bool canRun(String key, {Duration duration = const Duration(milliseconds: 1000)});

/// 输入防抖（debounce，尾沿触发）。
/// 静默满 [duration] 才执行最后一次传入的 [callback]；窗口内重复调用
/// 重置计时（以最后一次为准）。默认 500ms（社区惯例）。
/// 回调在 Timer 中执行，异常按未捕获异步异常传播（调用方自负）；
/// 页面销毁前待执行的防抖建议先 [cancel]。
/// key 命名空间与 [canRun] 共享，取名建议同上（带场景前缀）。
void debounce(String key, void Function() callback,
    {Duration duration = const Duration(milliseconds: 500)});

/// 清除该 key 的全部限制状态（待执行防抖 ＋ 防连点冷却），立即可再触发。
void cancel(String key);

/// 清空全部状态（取消所有待执行 Timer）；登出 / 测试隔离用。
/// widget 测试中触发过锁窗 / 防抖的，用例结束前调 [clear]（或把时间推过
/// 窗口），否则残留 Timer 会导致 flutter_test「Timer 仍活跃」断言失败。
void clear();
```

参数校验（两主方法同规）：key 经 `trim()` 后为空抛 `ArgumentError`
（仓库先例 VersionUtils；**与 Blankj 的 `isEmpty` 不等价**——Blankj 仅拒
null/空串、纯空白 `' '` 是合法 key，本方案 `' '` 也抛，见 §3.4）；
duration 为负抛 `ArgumentError`。duration 零为退化形态（见 §3.4 偏差点）。

回调类型用 `void Function()`（纯 Dart，不引 flutter/foundation 的 VoidCallback）。

### 3.3 实现设计：Timer-map（非时间戳比较）

```dart
final Map<String, Timer> _throttleTimers = {}; // 冷却中（前沿锁窗）
final Map<String, Timer> _debounceTimers = {}; // 待执行（尾沿重置）

bool canRun(String key, {Duration duration = d1000}) {
  _checkArgs(key, duration);
  if (_throttleTimers.containsKey(key)) return false;
  _throttleTimers[key] = Timer(duration, () => _throttleTimers.remove(key));
  return true;
}

void debounce(String key, void Function() callback, {Duration duration = d500}) {
  _checkArgs(key, duration);
  _debounceTimers.remove(key)?.cancel();
  _debounceTimers[key] = Timer(duration, () {
    _debounceTimers.remove(key);
    callback();
  });
}
```

选 Timer-map 而非 Blankj 时间戳比较的依据（v2 修正：原「时间戳方案必须
真等真实时长」表述过强——fake_async 亦 fake `package:clock`〔实现见
fake_async.dart:107/182〕，且时间戳方案可走 `TimerUtils.now` 式注入时钟
先例获得确定性；正确依据是**免钩子**而非「不可测」）：

1. **零测试钩子**：时间戳方案要确定性测试必须开时钟缝——公开可注入
   clock（如 `TimerUtils.now` 先例，扩公开面）或引入 `package:clock` 依赖。
   Timer-map 两条路都不用：状态即 Timer，fakeAsync elapse 直接确定性推进
   （fake_async 只接管 Timer/microtask，Stopwatch/`DateTime.now` 不接管——
   grep 实测其 lib/ 对 `stopwatch` 零命中；直调先例见 §2.3）。
2. **免清扫**：Blankj 需 CACHE_SIZE=64 懒清扫因时间戳常驻 map；Timer 到期
   自移除，map 大小 = 活跃窗口数，天然有界。
3. **零新依赖**：仅 `dart:async`（SDK）；`package:clock` 路线则新增依赖面。

### 3.4 与 Blankj 的语义偏差（诚实清单）

| 点 | Blankj | 本方案 | 定性 |
|---|---|---|---|
| duration=0 | 同轮多次调用都放行 | Timer 下轮才移除，同步第二次仍被挡一轮 | 微差，dartdoc 注明（零时长无实用意义） |
| 到期判定时机 | 调用瞬间读钟比较 | Timer 由事件循环调度；事件循环阻塞期间到期的，恢复后同轮调用仍可能被挡一轮 | 微差，接受（PR6）——阻塞期罕见且影响限于多挡一轮 |
| 时钟 | elapsedRealtime 单调 | Timer 事件循环调度（天然单调，不受系统改钟影响） | 等价 |
| 空 key 判定 | `isEmpty`——仅拒 null/空串，纯空白 `' '` 是合法 key | `trim()` 后为空即抛（`' '` 也抛） | 有意不等价（PR1 裁）：对齐仓库先例 VersionUtils，防手滑传空白 key 静默失效防抖 |
| 空 key 异常型 | IllegalArgumentException | ArgumentError | Dart 惯例对齐 |
| 载体 | 静态类＋ConcurrentHashMap | 实例＋顶层单例（单线程事件循环无需并发 map） | 仓库 API 分类法 |
| map 清扫 | 64 容量懒清扫 | Timer 自清，无清扫 | 等价偏简 |

### 3.5 备选形态（评审已过，裁决记录）

- **静态类＋静态私有状态**（Blankj 直译）：调用点最短，但违反 README
  「有状态＝实例单例」分类法——评审维持实例＋单例，落选。
- **方法名**：PR3 裁定取 `canRun`（2026-11-25）——询问即锁窗、自释义，
  同时消解 `isValid` 的「纯谓词」误读与「类名防抖 / 方法节流」名实不符；
  `isValid`（Blankj 同名、翻译对拍容易，但读作纯判断实际有副作用）与
  `tryAcquire`（许可语义最准，但引入并发术语）落选。签名冻结后改名即
  破坏性改动，此处为最后改名点。

## 四、受影响文件（7 件）

| # | 文件 | 改动 |
|---|---|---|
| 1 | `lib/datetime/debounce_utils.dart` | 新增（落 datetime/——timer_util / timeline_util 同族时间控制域；仅 import dart:async，含作者头＋import 分组头＋`/// 依赖：` 标注行〔PR9：patterns.md 既有规约，标零第三方依赖〕＋中文 dartdoc） |
| 2 | `test/datetime/debounce_utils_test.dart` | 新增（fakeAsync 直调用例族，先例见 §2.3） |
| 3 | `lib/cutils.dart` | datetime 块（现 18-21 行）＋1 export |
| 4 | `test/cutils_barrel_test.dart` | ＋1 锚 test（debounceUtil / DebounceUtils / canRun） |
| 5 | `CHANGELOG.md` | **并入既有 `0.6.0（未发布）` 节**（PR10：该节已由同日 datetime-absorb 方案建立〔CHANGELOG.md:5 已核实〕，feat 条目追加其后，不另起节） |
| 6 | `README.md` | 模块地图 datetime 行（说明带「防抖/节流（debounce/throttle）」关键词〔PR12〕）＋API 风格有状态清单＋debounceUtil＋key 取名建议 |
| 7 | `.claude/memory/NAVIGATION.md` | datetime/ 行补 debounce_utils（同样带防抖/节流关键词〔PR12〕） |

范围外（不做）：example 演示页、Widget 包装、in-flight 防重入。

## 五、测试计划（test/datetime/debounce_utils_test.dart，v2 按 PR4 补强）

用例形态：`fakeAsync(...)` 直调（先例 §2.3）；**每用例新建局部实例**
`DebounceUtils()` 防跨用例状态污染，全局单例 `debounceUtil` 单独一条
clear 专测。

throttle（canRun）：
1. 首次 true；窗口内同 key false；fakeAsync elapse 过窗后再 true
2. 边界等号：elapse 999ms 仍 false、1000ms 后 true（默认窗）；自定义
   duration（如 300ms）同验——非默认值生效
3. 新窗口锚点：窗口自「放行那次调用」起算，被拒调用不续窗
   （t0 放行 → t0+999 拒 → t0+1000 后放行，而非被 t0+999 推到 t0+1999）
4. 不同 key 互不影响（A 锁窗不挡 B）
5. key 空 / 纯空白（`' '`、`'\t'`）抛 ArgumentError；duration 负抛
6. cancel(key) 后冷却解除，立即可再 true
7. duration=0：同步第二次 false、elapse 一轮后 true（锁定退化语义）
8. cancel / clear 对不存在的 key 无害（不抛）

debounce：
9. 静默期满执行一次（fakeAsync elapse 500ms 默认窗）
10. 窗口内重复调用重置计时：elapse 半程再调、再 elapse 满窗才执行，
    共 1 次、**执行的是最后一次传入的回调**（用可区分回调验证）
11. 中途 cancel(key) 不执行
12. 不同 key 独立计时
13. key 空 / 纯空白 / duration 负抛 ArgumentError
14. 执行后 map 自清（再调用重新计时）
15. 回调抛错：回调内 throw——异常按未捕获异步异常传播（Zone 捕获断言），
    且 map 状态自清不泄漏锁
16. 回调内重入：回调执行中再 debounce 同 key——重新计时正常（新窗）

跨法互扰：
17. 同 key 跨两法：canRun('k') 锁窗不挡 debounce('k') 计时；
    cancel('k') 双清（冷却＋待执行同清）

全局面：
18. 全局单例 `debounceUtil` 存在性 + clear() 后可再用（单例状态治理）

barrel 锚：`debounceUtil` / `DebounceUtils` / `canRun` 经 cutils.dart 可见。

## 六、下游影响 / 风险 / 回退

- **下游影响**：纯新增公开符号（4 方法＋1 类＋1 单例），零既有签名变动、
  零新依赖（dart:async 仅 SDK）；不 import 本模块的下游零感知。
- **风险**：公开面签名即冻结面（pre-1.0 仍尽量稳）；全局单例状态跨测试
  污染——测试 setUp/tearDown 走 clear()；Timer 回调异常传播语义已在
  dartdoc 声明；**key 全局命名空间碰撞**（PR7）——不同页面同 key 互斥，
  取名建议带场景前缀（`'login-submit'`），dartdoc / README 写明；下游
  widget 测试残留 Timer 触发 flutter_test 断言失败——clear() dartdoc 已写
  治理提示（PR11）。
- **回退**：删 2 新文件＋revert 5 处小改即整体回退。

## 七、验证

TDD（RED→GREEN）→ `dart analyze`（零 warning 硬门）→ `flutter test`
（新文件＋barrel＋全量）→ 交付汇报（复写档收尾：工作区 diff 评审包＋隔离终审）。
