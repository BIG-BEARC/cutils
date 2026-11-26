# Code Review：cutils 全工程（2026-11-25）

> 评审范围：`lib/` 全量逐行读（59 文件 / 10,682 行）；`test/`（58 文件 / 8,158 行）与 `example/lib`（14 文件 / 1,272 行）模式扫描 + 重点抽查；README / CHANGELOG / pubspec 用 grep + 结构略读。审查对象 = master @ `bfe512e` + 工作区未提交改动（10 个修改 + 11 个未跟踪）。
> 证据基线：`flutter analyze`（根 7.3s / example 10.3s）均 `No issues found!`；`flutter test` → `01:23 +574: All tests passed!`；行为探针放在仓外 `/tmp/cutils_review/`（4 个测试探针 + 2 个脚本）。基线与探针采集于 2026-11-25，2026-11-26 复跑 `probe_misc_test.dart`、`probe_ipv4.dart`、`probe_datetime.dart`（UTC+8 与 America/New_York 两种时区），结果一致；本文成文于 2026-11-26。
> 纪律：只评审不改码。发现分级为建议，裁决归需求方。

## 〇 结论与口径

**结论：工程整体是健康的（静态分析零告警、574 条测试全绿、文档覆盖面广），但 `log_collector` 有 4 条缺陷在真实故障下会放大问题或顶掉宿主 App 的能力，建议在 0.6.0 发布前修掉。** 另有 19 项公开 API 在常见输入下给错结果，建议本版一并处理；其余是健壮性和一致性问题，可排期。

- 数量：P0 4 条（第二节）、P1 19 项（第三节）、P2 与轻微问题 111 行表格 + 8 条列表（第四节，按模块）。
- 定级：🔴 P0 = 默认配置就能踩到，或者会自我放大、吞掉宿主 App 的能力；🟡 P1 = 公开 API 在常见输入下结果错误，或与文档矛盾；🟢 P2 = 特定输入才触发，或健壮性 / 一致性 / 文档问题。
- 可达性：L1 = 默认参数或常规调用就能踩到；L2 = 特定输入或环境才触发。标题里标了 L2 的是后者，没标的按常规调用可达。
- 证据：【实跑】= 本会话用探针跑出来的；【读】= 读源码得出的结论、未运行；❓ = 未验证，附怎么验（第六节）。
- 收尾档：审查类（结论即交付）。全程只读，评审对象（lib / test / example / README / CHANGELOG / pubspec）一个字节都没改，没有提交。

### 勘误（相对 2026-11-25 对话版报告）

2026-11-25 在对话里交付过一版报告，下面几处的位置或数字写错了，以本文为准；除第 ⑨ 行是数字口径更正外，结论本身都不变。

| # | 对话版写法 | 实际 | 性质 |
|---|---|---|---|
| ① | 省份表挂在 `regex_constants.dart` 第 434-471 行 | 在 `lib/regex/regex_utils.dart:434-471`（`ID_CARD_PROVINCE_DICT`）；`lib/regex/regex_constants.dart` 全文只有 309 行 | 位置错 |
| ② | 「查看器每次刷新全量解析文件」记在 `log_viewer_data.dart` 第 291-342 行 | 全量解析在 `lib/log_collector/log_storage.dart:291-342`（`_getLogsFromFiles`），查看器（`lib/log_collector/view/log_viewer_data.dart:25`）只是调用 `getAllLogs()` | 位置错 |
| ③ | 「网络日志没有脱敏钩子」记在 `route_log_observer.dart` 第 159-188 行 | 在 `lib/log_collector/log_collector_helper.dart:159-188`（`network`），`_truncate` 在同文件 `:221-223` | 位置错 |
| ④ | P1-9「库的文档没写」没给位置 | `lib/crypto/crypto_utils.dart:93` | 补全 |
| ⑤ | 「导出 catch-all」记在 `log_viewer.dart` 第 173-184 行 | `lib/log_collector/view/log_viewer_panel.dart:173-184`（`_exportLogs()`，`catch (_)` 在 `:180`） | 位置错 |
| ⑥ | `isWeek`「现有用例只测了 0」 | `test/datetime/wave_c1_date_test.dart:66-72` 测的是 0（`:68`）和 null（`:72`） | 表述不全 |
| ⑦ | debounce 测试「18 条」 | 注释头（`test/datetime/debounce_utils_test.dart:7`）写「18 条 + barrel 锚」，文件内实际 22 个 `test(`（10 / 8 / 4），barrel 锚另在 `test/cutils_barrel_test.dart:45-51` | 结论改为「注释与实际不符」 |
| ⑧ | P0-1「共跑 4 轮」「+4s 时 5498～8104 次」 | 实际 5 轮：1 轮未触发（触发时目录里还没有日志文件），4 轮触发；其中 3 轮采样到 +4s（5793 / 5498 / 8104 次），1 轮是早期探针版本只采样到 +1.4s（1595 次，结束总数 1599） | 轮数与采样点更正 |
| ⑨ | `randomString`「20000 次里 23 次为空串」 | 探针共跑 4 轮（2026-11-25 三轮 + 2026-11-26 复跑一轮），空串分别 27、29、23、22 次，最长都是 1023；`randInt(10, start: -5)` 的样本每轮不同，本文只列一轮并注明 | 数字口径更正 |
| ⑩ | 「3 个测试探针 + 1 个脚本」 | 4 个测试探针 + 2 个脚本 | 数量更正 |

另：对话版里括号内的「单个大写字母 + 数字」是评审笔记的内部编号，不是行号，本文已全部去掉。

## 一、覆盖面与基线

| 范围 | 规模 | 覆盖方式 |
|---|---|---|
| `lib/` | 59 文件 / 10,682 行 | 全量逐行读 |
| `test/` | 58 文件 / 8,158 行 | 模式扫描 + 重点抽查 |
| `example/lib` | 14 文件 / 1,272 行 | 模式扫描 + 4 个文件抽查 |
| README / CHANGELOG / pubspec | — | grep + 结构略读 |

机械基线只证明「能构建、现有测试通过」，不代表下游集成可用：`flutter analyze` 根 7.3s、example 10.3s，均 `No issues found!`；`flutter test` → `01:23 +574: All tests passed!`。

行为探针（放在仓外 `/tmp/cutils_review/`，对仓库只读；复跑命令见文末附录）：

| 探针 | 跑法 | 验什么 |
|---|---|---|
| `probe_logloop_test.dart` | `flutter test` | P0-1 ～ P0-4（日志重复、失败回环、卡片类型硬转、初始化叠加） |
| `probe_misc_test.dart` | `flutter test` | 正则、随机数、加密、数值、扩展、营业日、系统 / 网络 / 文件、键盘 |
| `probe_archive_test.dart` | `flutter test` | zip 归档完整性 |
| `probe_smoke_test.dart` | `flutter test` | 冒烟：仓外的测试文件能否针对本工程跑 |
| `probe_datetime.dart` | `dart` 脚本（assert 未开启；UTC+8 与 America/New_York 两种时区） | 营业日、`isWeek`、`formatDate`、生肖星座 |
| `probe_ipv4.dart` | `dart` 脚本 | `isIPv4` 与 `isIP`、`isIPv6`、`isInteger`、新旧 sha1 常量 |

## 二、P0（4 条，都在 log_collector）

### P0-1 🔴 存储写不进去时，日志系统会自己给自己刷日志（L2）

- 位置：`lib/log_collector/log_storage.dart:169`，写文件失败 → `debugPrint('LogStorage: Failed to store log: $e');`
- 位置：`lib/log_collector/log_storage.dart:195`，归档失败 → `debugPrint('LogStorage: Failed to archive log: $e');`
- 位置：`lib/log_collector/log_interceptor.dart:63-79`，`DebugPrintInterceptor` 把每条 `debugPrint` 原样再采集进收集器，不区分来源
- 位置：`lib/log_collector/log_collector.dart:142-144`，队列满时丢弃**新来**的日志
- 机制：写盘失败 → 用 `debugPrint` 报错 → 拦截器把这条报错当新日志收进来 → 收集器再写盘 → 又失败 → 又 `debugPrint`。每转一圈多一条，存储不恢复就停不下来。
- 触发：日志目录不可写（磁盘满、权限、文件被占用）。`quickInitialize` 默认同时打开文件存储和 DebugPrint 拦截器（`lib/log_collector/log_collector_helper.dart:25`、`:28`）。
- 证据【实跑】（`probe_logloop_test.dart` 的回环用例）：把日志目录 `chmod a-w` 后写入 1 条日志，观察 `debugPrint` 被调用的次数和队列长度。共跑 5 轮，1 轮没有触发（触发时目录里还没有日志文件，早期探针版本），4 轮触发。

| 轮次 | 探针版本 | `debugPrint` 调用次数（触发时 / +200ms / +600ms / +1.4s / +4s） | 队列长度（+200ms / +600ms / +1.4s / +4s） | 10 条真实日志进了几条 | 目录恢复可写后的总次数 |
|---|---|---|---|---|---|
| 1 | 早期 | 未触发（0 / 0 / 0 / 0） | 0 / 0 / 0 | 未统计 | 0 |
| 2 | 早期 | 0 / 148 / 495 / 1595 | 74 / 248 / 798 | 未统计 | 1599 |
| 3 | 最终 | 0 / 288 / 885 / 2363 / 8104 | 144 / 443 / 1000 / 999 | 未统计 | 8107 |
| 4 | 最终 | 0 / 222 / 690 / 1815 / 5793 | 111 / 345 / 908 / 1000 | 5 | 7421 |
| 5 | 最终 | 0 / 116 / 603 / 1515 / 5498 | 58 / 302 / 758 / 999 | 4 | 7259 |

- 读数：队列默认上限 1000（`lib/log_collector/log_collector_config.dart:71`），第 3～5 轮到 +4s 时已到 999～1000；打满后写入 10 条真实日志只有 4～5 条进了队列（第 4、5 轮统计了这一项），其余被「队列满丢新」丢弃；失败信息在 `Cannot rename file … (OS Error: Permission denied, errno = 13)` 和 `Cannot delete file …` 之间交替；把目录改回可写、排空队列后循环自行结束，`debugPrint` 总数不再增加（第 5 轮停在 7259），队列归 0。
- 影响：主线程被占满；真实业务日志被挤掉；导出文件和查看器里全是失败噪音。
- release 包里是否同样自激未实测（❓，验法见第六节）。拦截器与构建模式无关，推断会。
- 建议：失败路径不要走 `debugPrint`，模块内其它地方已统一用 `developer.log`（如 `lib/log_collector/log_output.dart:165`）；再给同类错误加「只报一次」或限频。两处都做最稳。
- 同根问题：上一轮评审（[评审-code-file-log-output.md](评审-code-file-log-output.md)）的 #1「debugPrint 回环」已在提交 `dd0cea8` 里对 `FileLogOutput` 修掉，孪生的 `LogStorage` 没有一起修。

### P0-2 🔴 `getAllLogs()` 返回的日志每条两份（L1）

- 位置：`lib/log_collector/log_storage.dart:253-266`，内存里的全部 + 文件里的全部直接拼接；`exportLogs`（`:376-400`）用同一套取数。
- 触发：同时开内存和文件存储（默认都开），且日志已落盘。
- 证据【实跑】（`probe_logloop_test.dart` 的重复用例，3 轮结果相同）：写入 3 条、等落盘后 `getAllLogs().length` = 6，内容 `dup-0|dup-0|dup-1|dup-1|dup-2|dup-2`；目录里只有 1 个文件。
- 影响：查看器靠 `_stableKey` 按内容去重把重复藏起来了（`lib/log_collector/view/log_viewer_data.dart:55-61`），但直接调 `getAllLogs()` 的下游会拿到双份，按条数统计或上传就翻倍；导出文件的重复是【读】推断——测试环境缺 path_provider 实现，`exportLogs()` 直接抛 `MissingPluginException`（❓）。
- 建议：`LogEntry` 入队时分配自增序号，取数按序号去重。不建议按内容去重：会把同一毫秒内两条内容相同的真实日志误合并。

### P0-3 🔴 异常拦截器接管了全局错误处理，但不转交给宿主原来的处理器（L1）

- 位置：`lib/log_collector/log_interceptor.dart:131-141`。原文：

```dart
    PlatformDispatcher.instance.onError = (error, stack) {
      collect(LogEntry(
        level: LogLevel.fatal,
        message: error.toString(),
        tag: 'dart_error',
        source: LogSource.exception,
        stackTrace: stack,
        error: error,
      ));
      return true; // 返回true表示已处理
    };
```

- 问题：`_previousPlatformOnError` 在 `lib/log_collector/log_interceptor.dart:110` 存下来了，却只在停止时（`:149`）拿来还原，运行期间从不调用；同一函数里 `FlutterError.onError` 分支（`:111-128`）是先 `_previousOnError?.call(details)`（`:113`）再采集，两边不对称；注释 `:99-100` 写着不能丢弃宿主 App 已注册的处理器。
- 大白话：`PlatformDispatcher.onError` 是整个 App「没人接住的异步异常」的总入口，崩溃上报 SDK（Crashlytics、Sentry 等）就挂在这里。拦截器把它换成自己的函数并返回 `true`（= 已处理，不要再往上抛），宿主原来的处理器从此收不到任何未捕获异常，崩溃上报静默失效。
- 触发：`quickInitialize` 默认开启异常拦截器（`lib/log_collector/log_collector_helper.dart:29`）。
- 证据：【读】。未接真实崩溃 SDK 实测（❓）。现有测试只验证「启动后装上了自己的处理器、停止后还原成原值」（`test/log_collector/log_interceptor_wave_a1_test.dart:17-59`），没有一条断言「运行期间原处理器被调用」；`lib/log_collector/README.md:341` 只说「异常拦截器会捕获所有未处理的异常，确保不影响应用正常运行」。
- 建议：运行期间先调原处理器再采集，与 `FlutterError.onError` 分支对齐。返回值怎么定是产品决策，见裁决区第 1 条。

### P0-4 🔴 初始化失败后再初始化，输出和拦截器会叠加；`dispose` 后 `debugPrint` 永久失声（L2）

- 位置：`lib/log_collector/log_collector.dart:94-119`：先把 outputs / interceptors 加进列表（`:98-105`），再 `await _storage?.initialize()`（`:108`，不在任何 try 里）；失败后 `finally` 只清了 `_initFuture`（`:116-119`），前面加的东西不回滚。
- 证据【实跑】（`probe_logloop_test.dart` 的初始化用例，3 轮结果相同）：第一次 `initialize()` 因存储路径非法抛 `FileSystemException`，`isInitialized` 仍为 false；换合法配置再初始化成功后，1 条日志被输出器收到 **2 次**；调 1 次 `debugPrint`，经 `getAllLogs()` 读到 4 条（推断 = 入队 2 条 × P0-2 的双份；「入队 2 条」未单独测）；`dispose()` 之后 `debugPrint` 不等于原先保存的函数，再调它，原函数收到 **0 次**。
- 失声机制【读】：第二次初始化时两个 `DebugPrintInterceptor` 都被启动，`debugPrint` 被包了两层（链式，所以调用一次时原函数只被执行 1 次，与探针读数一致）；`dispose()` 按列表正序停止（`lib/log_collector/log_collector.dart:254`）：第一个停止时还原并把备份置空（`lib/log_collector/log_interceptor.dart:84-88`），第二个停止时把 `debugPrint` 还原成「第一层的包装」。于是留下一个备份为空的包装函数，之后整个进程里所有 `debugPrint` 输出（包括宿主 App 自己的）都被丢掉。
- 触发：第一次初始化失败后再初始化（路径写错、目录无权限、重试逻辑）。
- 影响：日志重复输出、重复上传；调试期 `debugPrint` 全部消失。
- 建议：`initialize()` 失败时回滚本次加入的 outputs / interceptors、`_config`、`_storage`；或把它们挪到存储初始化成功之后再注册。`addInterceptor`（`lib/log_collector/log_collector.dart:204-207`）返回的 Future 调用方容易漏 await，属同类隐患【读】。

## 三、P1（19 项）

### P1-1 🟡 营业日计算不理会 UTC 输入（L1）

- 位置：`lib/datetime/date_utils.dart:922-927`（截止点构造在 `:922-923`，比较在 `:924`）。
- 证据：【实跑】UTC+8 环境：传 UTC 时间 `2026-11-25T20:00Z`（即北京 11-26 04:00，已过 04:00 截止点）得 `2026-11-25 04:00`，早了一天；同一时刻改传本地时间 `2026-11-26 04:00` 得 `2026-11-26 04:00`。`dart` 脚本另测：UTC `2026-10-11T20:00Z` → `2026-10-11 04:00`（应为 `2026-10-12 04:00`，同样早一天）；纽约时区（TZ=America/New_York）下同一组样例算对（UTC `2026-10-12T03:00Z` → `2026-10-11 04:00`）。
- 问题：`DateTime(checkoutTime.year, …, h, m, s)` 直接拿 UTC 的年月日时分秒当本地时间建截止点，没有 `toLocal()`。
- 影响：已随 0.4.0 发布（`CHANGELOG.md:66`）；`test/datetime/business_date_test.dart` 的 8 条用例无一传 UTC 时间（在该文件 grep `DateTime.utc`、`isUtc`、`toLocal` 均 0 命中）；服务端给 UTC 时间戳是常态，直接影响日结与营业日报表。
- 建议：入口先 `checkoutTime.toLocal()`，或按 `isUtc` 用 `DateTime.utc` 建截止点；补 UTC 用例。

### P1-2 🟡 UUID v5 的结果取决于调用顺序（L1）

- 位置：`lib/identifier/uuid_utils.dart:28-34`（缓存键在 `:29`；`_cache` 定义在 `:14`，无上限）。
- 证据：【实跑】dns 与 url 两个命名空间先后调用得到同一个值 `0e092d6e-dfb6-587a-81e5-b5de5516917b`；先 `clearCache()` 再用 url 命名空间调用得 `48414203-5358-51fa-9611-1b3e449287f3`。
- 问题：缓存只按 name 建键、不含命名空间，先到者写入、后来者直接命中。
- 影响：同一 name 在不同命名空间下应得到不同 UUID，现在结果取决于调用顺序；现有测试只用了 dns 命名空间（`test/identifier/uuid_utils_test.dart:52-85`，8 处调用）。
- 建议：缓存键加命名空间；缓存设上限。

### P1-3 🟡 小键盘按键全部识别为空（L1）

- 位置：`lib/system/keyboard_util.dart:47-49`。
- 证据：【实跑】`numpadEnter`、`numpad0`、`numpad1`、`numpadAdd`、`select` → 空（`character` 传 null 或传 `"0"` 都是空）；对照组 `keyA` → `a`、`digit1` → `1`。`analysisKeyEvent(` 在 test/ 下 0 命中。
- 问题：`keyId > 255` 本意是滤掉功能键，但 Flutter 给小键盘键的 keyId 自带高位标志、恒大于 255，两张小键盘映射表（`lib/system/keyboard_util.dart:133-148` 与 `:203-214`）永远走不到。
- 影响：POS 小键盘录入场景直接相关；同文件另有恒真判断（`lib/system/keyboard_util.dart:44-46`）与「下面面」错字（`:39`）。
- 建议：改按 `character` 取值或用白名单；补小键盘用例。

### P1-4 🟡 writeString / writeBytes 默认是追加（L1，语义待裁决）

- 位置：`lib/file/file_utils.dart:365`（writeString）与 `:389-391`（writeBytes）。
- 证据：【实跑】`writeBytes(bytes, file, null)` 连调两次 → 文件 6 字节；对已有 4 字节的文件再写 → 内容 `[9, 9, 9, 9, 1, 2, 3]`。文档只写「写入数据」（`lib/file/file_utils.dart:323`、`:374`），没提默认追加；同文件的 `writeStringFile` / `writeJsonCustomFile`（`:493-504`）默认覆盖。
- 问题：`mode: fileMode ?? FileMode.append`——不传 mode 时追加，与同文件两个兄弟方法相反。
- 影响：`writeBytes(` 在 test/ 下 0 命中；下游若按「写入」理解会得到翻倍的数据。是否有意需确认，见裁决区第 2 条。
- 建议：改 `FileMode.write` 与兄弟方法对齐，或文档写明「默认追加」。

### P1-5 🟡 日志轮转失败后不收尾，坏 sink 留在字段里（L2）

- 位置：`lib/log_collector/log_storage.dart:181-183`（flush / close 无保护）与 `:208-210`（删旧文件无保护）。
- 证据：【读】`_openSink`（`lib/log_collector/log_storage.dart:139`）见 `_fileSink` 非空就直接返回，之后不再尝试重建；删旧文件失败会跳过建新文件与大小清零（`:214-216`），于是每写一条都重试一次轮转。P0-1 探针里「rename 失败 / delete 失败交替出现」就是这两处。
- 问题：flush / close 抛异常后坏 sink 留在字段里；轮转半途失败不收尾。
- 影响：存储一旦遇到瞬时错误（文件被占用等）就永久半死。
- 建议：`FileLogOutput` 已修过同样的问题（`lib/log_collector/log_output.dart:194-207`），照搬其处理即可。

### P1-6 🟡 randInt 的实际范围与文档不符（L1）

- 位置：`lib/identifier/random_utils.dart:53-57`。
- 证据：【实跑】文档写「between start and end inclusive」，实现是 `return _random.nextInt(end) + start;`（`lib/identifier/random_utils.dart:56`），实际范围是 `[start, start+end)`：`randInt(10)` 抽 20000 次取值 0～9；`randInt(1, start: 5)` 三次都是 5；`randInt(0)` 抛 `RangeError`（Must be positive and <= 2^32）；`randInt(10, start: -5)` 一轮样本 `[-1, -4, 2, -5, 2]`（每轮不同）。
- 问题：文档说闭区间，实现是左闭右开且 `end <= 0` 直接抛底层异常。
- 影响：按文档使用的调用方会拿到偏小一号的范围。
- 建议：见裁决区第 4 条。

### P1-7 🟡 isQQ 是子串匹配（L1，行为待裁决）

- 位置：`lib/regex/regex_utils.dart:191-193`（return 在 `:192`）。
- 证据：【实跑】`isQQ("abc12345xyz")` → true；`isQQ("012345")` → true；`isQQ("12345")` → true。`REGEX_QQ_NUM`（`lib/regex/regex_constants.dart:97`）是 `[1-9][0-9]{4,}`，没有首尾锚点；底层 `matches()`（`lib/regex/regex_utils.dart:201`）就是 `hasMatch`。
- 问题：任何包含 5 位以上纯数字子串的字符串都判 true，前导 0 也放行。
- 影响：`isQQ(` 在 test/ 下 0 命中；用作表单校验时拦不住脏输入。
- 建议：加首尾锚点，与 `isMobileExact` 口径一致；行为收窄，见裁决区第 3 条。

### P1-8 🟡 身份证日期校验放过无效日期（L2）

- 位置：`lib/regex/regex_constants.dart:30`（18 位证号正则的日期段）。
- 证据：【实跑】校验位正确的前提下：月 00 日 00 → true；4 月 31 日 → true（月 13、日 32 → false）。
- 问题：日期段只查位数不查语义。
- 影响：无效身份证号通过 `isIDCard18Exact`。
- 建议：正则收紧或校验后补 `DateTime` 构造验证。

### P1-9 🟡 xorCode 会产出无法编码的字符（L2）

- 位置：`lib/crypto/crypto_utils.dart:96-105`。
- 证据：【实跑】`xorCode("中", "38445")` 得到孤立代理项（codeUnits `[55296]`），内存里能还原，但转 UTF-8 变 `[239, 191, 189]`（替换字符，数据已损坏）；`xorCode("A", "65536")` 得 codeUnits `[55296, 56385]`，往返还原失败。密钥含非数字（`"abc"`、空串）或负数（`"-1"`）抛 `ArgumentError`，超出 16 位的不拦。
- 问题：XOR 结果落在代理项区间的字符无法正常编码存储。
- 影响：密钥选不好时静默损坏数据；example 的注释知道这个问题（`example/lib/demos/crypto_demo.dart:25`），库的文档没写（`lib/crypto/crypto_utils.dart:93`）。
- 建议：文档写明约束；或改为对 UTF-8 字节做 XOR。

### P1-10 🟡 NumUtils 的舍入走的是 double（L1）

- 位置：`lib/num/num_utils.dart:34-48`。
- 证据：【实跑】`getNumByValueString("1.005", fd: 2)` → 1.0；`"2.675"` → 2.67；`"1.115"` → 1.11；`"1.006"` → 1.01；`"abc"` → null；`getNumByValueDouble(1.005, 2)` → 1.0。实现是先 `double.tryParse` 再 `toStringAsFixed`。
- 问题：类文档称「基于 Decimal 提供防精度丢失」（`lib/num/num_utils.dart:8`）并建议金额计算用此族（`:16`），但这两个方法仍是 double 舍入，经典反例全部复现。
- 影响：按文档选它做金额舍入的下游会拿到错值。
- 建议：改走 `Decimal.parse(...).round(scale:)`，或在文档写明这两个方法是 double 舍入。

### P1-11 🟡 字符串 / 整数扩展的 4 个边界错误（L1/L2）

- 位置与现象（均【实跑】）：
  - 负数千分位：`(-123456).thousandSeparatedFormat` → `-,123,456`（`lib/ext/int_ext.dart:75-90`）；double 版已处理并留了注释（`lib/ext/double_ext.dart:58-60`），int 版漏改。
  - emoji 被拆：`'a😀b'.reverse()` 的 codeUnits 是 `[98, 56832, 55357, 97]`（`lib/ext/string_ext.dart:403-414`）；`formatDigitPatternEnd`（`:381-388`）同样按 code unit 切。
  - 分组残留分隔符：`'123456'.formatDigitPattern(digit: 2, pattern: '--')` → `12--34--56-`；`digit: 0` → ` a b c`（`lib/ext/string_ext.dart:368-378`，样例入参 `'abc'`）。
  - 短串抛异常：`'123'.hideNumber()` 抛 `RangeError`；`start > end` 抛 `RangeError`（`lib/ext/string_ext.dart:396-400`）。
- 影响：以上 4 个符号在 test/ 下均 0 命中（`thousandSeparatedFormat`、`hideNumber(`、`formatDigitPattern(`、`.reverse()`）。
- 建议：负数先摘符号；分组按 rune 切并对齐长度；`hideNumber` 对短串给安全行为。

### P1-12 🟡 readBySink 丢掉换行（L2）

- 位置：`lib/file/file_utils.dart:441-445`。
- 证据：【实跑】3 行文件读回 `line1line2line3`（长度 15，不含换行）。
- 问题：逐行 `read` 后直接拼接，换行符没有拼回去。
- 影响：多行文本被粘成一行。
- 建议：拼接时补 `\n`，或文档写明返回内容不含换行。

### P1-13 🟡 sp_util 把整份列表打进日志（L2）

- 位置：`lib/storage/sp_util.dart:183-184`。
- 证据：【读】文件头写「日志只记录 key」（`lib/storage/sp_util.dart:34`），`putJsonable` 路径实际打印整个 list。
- 问题：与自身约定不符，长列表刷屏且可能带敏感内容。
- 影响：日志噪音与潜在的敏感数据外泄面。
- 建议：打印长度或截断预览，不打印全量。

### P1-14 🟡 NetworkLogOutput 是公开的空壳（L1，去留待裁决）

- 位置：`lib/log_collector/log_output.dart:274-303`。
- 证据：【读】构造函数直接抛异常（`lib/log_collector/log_output.dart:292-295`）；`output()` 里是 `// TODO: 实现网络输出逻辑`（`:300`，lib/ 下唯一的 TODO，grep 命中 1 处）。
- 问题：类经 barrel 对外导出，下游 `new` 一下就崩。
- 影响：公开 API 表面上的可用类实际不可用。
- 建议：见裁决区第 6 条（实装 / 标废弃 / 移出导出面三选一）。

### P1-15 🟡 CHANGELOG 0.6.0 漏了两项

- 位置：`CHANGELOG.md:5-24`（0.6.0 未发布段）。
- 证据：【读】该段没提 `isMobileExact` 新增的 `newSegments` 参数（`lib/regex/regex_utils.dart:41`）和新增的 `getMatches`（`:207`）。【实跑】`getMatches(r"\d+", "a1b22c333")` → `[1, 22, 333]`。
- 问题：发版前 CHANGELOG 与实际改动不同步。
- 影响：下游看不到行为面变化。
- 建议：0.6.0 发布前补两行。

### P1-16 🟡 两个配置项是摆设（L2）

- 位置：`lib/log_collector/log_collector_config.dart:47`（enableCompression）与 `:50`（logFormat）；默认值在 `:73-74`，copyWith 在 `:119-120`、`:135-136`。
- 证据：【读】grep 全 lib/（排除定义文件）对 `enableCompression`、`logFormat` 的读取 0 命中；`lib/log_collector/README.md:151` 还在介绍 `enableCompression`。
- 问题：配置项收了值但没有任何消费方。
- 影响：下游配置了不生效，文档误导。
- 建议：实装或删除，二选一。

### P1-17 🟡 日志条目卡片对 extra 硬类型转换（L2）

- 位置：`lib/log_collector/view/log_viewer_entry_tile.dart:141-157`。
- 证据：【实跑】探针 C：`extra` 里 `method` 是 int 时抛 `_TypeError`（type 'int' is not a subtype of type 'String?'）；`statusCode` 是字符串 '200' 时抛 `_TypeError`（type 'String' is not a subtype of type 'int?'）；格式正确的 extra 不抛。
- 问题：渲染层对 `extra` 做硬 cast，类型稍偏就崩面板。
- 影响：只有自定义 output 写了非标准 extra 才触发。
- 建议：cast 前先做 `is` 判断，渲染不了的字段跳过。

### P1-18 🟡 isWeek 把「整 7 天」和跨夏令时的两周判成同一周（L2）

- 位置：`lib/datetime/date_utils.dart:468-470`。
- 证据：【实跑】`dart` 脚本：基准日是周六时，`+6天23时59分` → true、`+7天0时0分` → true、再加 1 毫秒 → false——口径是「相差不足或等于 168 小时」而不是「同一自然周」；2026-10-25 与 2026-11-01（分属 10-19、10-26 两周）→ true，UTC+8（相隔 166 小时 59 分）与纽约时区（167 小时 59 分）都是 true。
- 问题：用毫秒差近似自然周，跨度上限口径含混，夏令时偏移下跨两周也判 true。
- 影响：`lib/datetime/timeline_util.dart:165` 也用它；现有用例只测了 0（`test/datetime/wave_c1_date_test.dart:68`）和 null（`:72`）。
- 建议：按「同一自然周」（对齐周起点）判定，或文档写明毫秒差口径。

### P1-19 🟡 randomString 的字符集和默认长度（L2，待裁决）

- 位置：`lib/identifier/random_utils.dart:21-28`。
- 证据：【实跑】字符集是 code unit 89..121（`lib/identifier/random_utils.dart:24`）：含 `[`、`\`、`]`、`^`、`_`、反引号 六个符号，没有数字和大写字母；不传 `length` 时长度随机（`:23`）：4 轮各 20000 次抽样，空串分别出现 27、29、23、22 次，最长都是 1023。
- 问题：默认长度随机（含空串可能）超出常见预期；字符集偏窄且含易混淆符号。
- 影响：用作验证码 / 临时密码时强度不足。
- 建议：见裁决区第 5 条。

## 四、P2 与轻微问题（按模块列表）

> 证据列口径：实跑＝探针或脚本实际运行；读＝读码结论，未运行。同一行后续引用是同行第一个全路径引用的简写。

### datetime

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/datetime/date_utils.dart:861-862` | `getDaysInMonth` 只用 assert 挡非法月份：`flutter test`（assert 开启）下 `getDaysInMonth(2026, 13)` 在 `:862` 抛 `_AssertionError`；`dart` 脚本直接运行（assert 未开启）时月 13、月 0 都返回 31（样例年份 2020）；month-0 的 assert 在 `:861`（其 `flutter test` 结果未采，仅【读】） | 实跑＋读 |
| `lib/datetime/date_utils.dart:642` | `getDayNumberInWeek` 不校验 `firstWeekday`：传 8 得 3、传 0 得 4（同文件其余 8 处有 assert） | 实跑 |
| `lib/datetime/date_utils.dart:249-250` | `yy` 遇 1 位年份抛 `RangeError`；`'99-01-01'` 用 `yy` 解析成 2099 年（文档 `:21`、`:63` 已写） | 实跑＋读 |
| `lib/datetime/date_utils.dart:997` | `getZodiacByMonthDay(2, 31)` → 双鱼座；`(4, 31)` → 金牛座；`(2, 32)` 抛 `ArgumentError` | 实跑 |
| `lib/datetime/date_utils.dart:853` | 俄文注释 | 读 |
| `lib/datetime/date_utils.dart:426` | `[isUtc]` 注释与实现不符；`:1020-1024` 同类 | 读 |
| `lib/datetime/date_utils.dart:1009-1016` | 2 月 29 日加减一年溢出到 3 月 | 读 |
| `lib/datetime/timer_util.dart:84-101` | 倒计时间隔小于周期时行为未定义 | 读 |
| `lib/datetime/timer_util.dart:37`、`:41` | 公开可变字段 | 读 |
| `lib/datetime/timer_util.dart:3`、`:32-33` | 仅为 `@visibleForTesting` 引入 `flutter/foundation` | 读 |
| `lib/datetime/date_utils.dart:246-278` | `formatDate` 不认识的占位符原样保留（`'yyyy-MM-dd hh:mm:ss a'` → `'2026-11-25 hh:30:00 a'`；`'yyyy-MMM-dd'` → `'2026-11M-25'`） | 实跑 |
| `lib/datetime/date_utils.dart:230-234` | `formatDateStr('abc')` 返回空串、不报错 | 实跑 |
| `test/datetime/debounce_utils_test.dart:7` | 头注释写「18 条 + barrel 锚」，文件内实际 22 个 `test(`（10 / 8 / 4 组），barrel 锚另在 `test/cutils_barrel_test.dart:45-51`；debounce_utils 本体未发现问题 | 读 |

### regex / json / crypto

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/regex/regex_utils.dart:265-274` | `isStrongPassword` 特殊字符集不含 `-`、`_`、`+`、`=`（`"Abcdef1!"` → true；`"Abcdef1-"`、`"_"`、`"+"`、`"="`、`"["`、`"abcdef1!"`、`"ABCDEF1!"` → false） | 实跑 |
| `lib/regex/regex_utils.dart:160` | `isURL("a://b")` → true；`isURL("www.example.com")` → false（宽松口径） | 实跑 |
| `lib/regex/regex_utils.dart:16`、`:434-471` | `cityMap`、`ID_CARD_PROVINCE_DICT` 是公开可变对象 | 读 |
| `lib/regex/regex_constants.dart:158-253` | `static Pattern` 区域可被外部改写 | 读 |
| `lib/regex/regex_constants.dart:158-159` | `basicDateTime` 的 `.` 没转义 | 读 |
| `lib/regex/regex_constants.dart:138-152` | 变更日志式注释 | 读 |
| `lib/regex/regex_constants.dart:21-26` | `regexIdCard15` 与 `REGEX_ID_CARD15` 重复，前者只被测试引用 | 读 |
| `lib/regex/regex_constants.dart:57` | `REGEX_USERNAME` 用了后行断言，Web 兼容性未验证（验法见第六节；`isUsername` 的默认正则即该常量，`lib/regex/regex_utils.dart:185`） | ❓ |
| `lib/regex/regex_utils.dart:201`、`:290-294` | `matches()`、`isIPv6` 每次调用重新编译正则 | 读 |
| `lib/regex/regex_utils.dart:215-224` | `hasMatch` 参数类型是 `Pattern` 但只处理 `RegExp` / `String` | 读 |
| `lib/regex/regex_utils.dart:178-180`、`:283-287` | `isIP` 与 `isIPv4` 同义重复（6 个样例结果一致） | 实跑 |
| `lib/regex/regex_utils.dart:237-241` | `isInteger`（接受 `007`）与 `REGEX_INTEGER`（`lib/regex/regex_constants.dart:103`，不接受前导 0）口径不一 | 实跑 |
| `lib/regex/regex_constants.dart:167-173`、`:303-308` | 旧常量 `sha1`、`sha256` 没有首尾锚点（`sha1.hasMatch("x" + 40 位 hex)` → true，`REGEX_SHA1` → false），与 `REGEX_SHA1` / `REGEX_SHA256` 重复 | 实跑 |
| `lib/json/json_utils.dart:36`、`:67`、`:133` | 解析失败把整段 payload 打进日志 | 读 |
| `lib/json/json_utils.dart:118-133`、`:161-172` | 非 Map 元素被静默丢弃 | 读 |
| `lib/crypto/crypto_utils.dart:27-31` | `encodeMd5File` 同步读整个文件；文档把 MD5、XOR 称作「加密」 | 读 |

> 不是问题：`isIPv4` / `isIPv6` 首尾锚点正常；`isIPv6` 把「双冒号开头接十六进制段」的探针样例判 true 是正确行为——`1abc` 是合法的 IPv6 段。

### identifier / event / barrel / num / byte

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/identifier/random_utils.dart:7`、`:11-17` | 非安全随机 `Random()` | 读 |
| `lib/identifier/random_utils.dart:11` | `randomColor` 通道最大 254（5000 次抽样），永远不出 255 | 实跑 |
| `lib/event/event_bus_util.dart:35` | 取消的订阅仍留在 `_subscriptions`；`:76` `_singleton = this;` 无效赋值；`:12` 顶层公开的 `abstract class Event` 名字太通用；`:20` 文档示例用了 `print(` | 读 |
| `lib/event/event_bus_util.dart:63-77` | `dispose()` 逐个 await 取消期间新注册的监听仍挂在旧总线上 | 读 |
| `lib/cutils.dart:20` | 导出了 `timeline_util.dart`，但没导出它用到的 `DayFormat`、`TimelineInfo` 等类型，只用 barrel 的下游写不出这些类型名 | 读 |
| `lib/num/num_utils.dart:22-31` | `isNum` 恒真；DecString 关系运算与命名不一致（`:301-344`） | 读 |
| `lib/byte/byte_utils.dart:173-175`、`:198-206` | `Endian.host` 被当成大端处理；`fromReadable` 每次编译正则（`:39-61`） | 读 |

money_utils、money_unit 未发现问题。

### ext / ui / log

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/ext/string_ext.dart:250-256` | `isUrl` 与 `RegexUtils.isURL` 口径相反（`'www.example.com'.isUrl` → true；大写 HTTPS → false） | 实跑 |
| `lib/ext/string_ext.dart:122-140` | `thousandSeparated` 不支持负数 | 读 |
| `lib/ext/string_ext.dart:81-83`、`:98` | 占位符不一致 | 读 |
| `lib/ext/string_ext.dart:159-183`、`:235-240`、`:259-263`、`:313-336` | 多处功能重复 | 读 |
| `lib/ext/string_ext.dart:338-348` | `compare` 文档写 -1/0/1、实现返回任意整数（`"a".compare("c")` → -1）；两边都 null → -1（`:342`） | 读 |
| `lib/ext/int_ext.dart:10`、`lib/ext/double_ext.dart:14` | `IntFormating`、`DoubleFormating` 拼写错误（应为 Formatting） | 读 |
| `lib/ext/int_ext.dart:136-148` | 单位口径混用：`currencyFormat` 族把入参当「分」、`autoUnitFormat` 当「元」；负数不出「万 / 亿」（`(-15000).autoUnitFormat` → `-15000`） | 实跑 |
| `lib/ext/int_ext.dart:23`、`:59`、`:101`、`:114`、`:138` | null 占位符多种写法；`:55-56` 文档自相矛盾 | 读 |
| `lib/ext/double_ext.dart:16` | `isNullOrEmpty` 只判 `this == null`，空数字符串不算空 | 读 |
| `lib/ext/object_ext.dart:17-23` | `'  '.isNullOrBlank()` → false，不把空白当空 | 实跑 |
| `lib/ext/widget_ext.dart:24-30` | 写死透明色、圆角 40、radius 60 | 读 |
| `lib/ext/ext_fun.dart:15-25` | 注释掉的 `AllExt` 死代码 | 读 |
| `lib/ui/calculate_utils.dart:14`、`:41` | 文本测量写死 `TextDirection.ltr`，没考虑 `textScaler`，系统放大字体时量出来偏小 | 读 |
| `lib/ui/image_utils.dart:37-42` | `cacheHeight` / `cacheWidth` 按逻辑像素传（应乘 devicePixelRatio）；`errorBuilder` 吞掉错误；写死 `'assets/images/'` | 读 |
| `lib/log/log.dart:18`、`:44`、`:63`、`:82`、`:101`、`:120`、`:139` | 顶层名 `logger` 太通用；6 处 release 早返回 | 读 |

### system / net / file / storage

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/system/device_info_util.dart:68` | Linux 下 `init()` 什么都没读就返回 true | 读 |
| `lib/system/device_info_util.dart:101-103`、`:115-117` | Windows、macOS 内层 catch 只打日志，`init()` 仍返回 true | 读 |
| `lib/system/device_info_util.dart:75-79` | `serialNumber` 的兜底走不到：device_info_plus 11.3.0 取不到时返回字面量 `"unknown"`，`isNotEmpty` 为真 | 读 |
| `lib/system/device_info_util.dart:123-140` | `buildWinUniqueId` 分段可碰撞：全空 → 空串的 MD5（`d41d8cd98f00b204e9800998ecf8427e`）；`['a','bc']` 与 `['ab','c']` 结果相同 | 实跑 |
| `lib/system/device_info_util.dart:215-234` | `_fetchWinID` 吞异常，取不到的机器共用同一个 ID | 读 |
| `lib/system/device_info_util.dart:30` | `_androidSdkInt = 16` 哨兵值 | 读 |
| `lib/system/device_info_util.dart:165-167`、`:178` | 文档复制粘贴 | 读 |
| `lib/system/device_info_util.dart:105-107` | 死注释 | 读 |
| `lib/system/device_info_util.dart:1-7` | import 无分组头 | 读 |
| `lib/system/device_info_util.dart:19`、`:35` | 同名易混（顶层 `deviceInfo` 实例与 `String get deviceInfo`） | 读 |
| `lib/system/device_info_util.dart:81` | 方法体内用 `///` | 读 |
| `lib/net/net_util.dart:55-65` | `start()` 没挂 `onDone`，流断了状态不更新 | 读 |
| `lib/net/net_util.dart:86-97` | `isConnectedNet` 只捕获 `TimeoutException` 和 `PlatformException`，其它异常上抛 | 读 |
| `lib/net/net_util.dart:81`、`:151-166` | 方法体内 `///`；英文注释 | 读 |
| `lib/net/lan_utils.dart:74-88` | 合法性校验放过非数字段：`'10.0.a.b'` 原样返回 | 实跑 |
| `lib/system/version_utils.dart:29` | `compare("1.0.0-beta", "1.0.0")` → 0，预发布被当同版 | 实跑 |
| `lib/system/system_utils.dart:151-152`、`:192` | 写死英文返回值 `'copy success'`、`'copy error'`、`'close'` | 读 |
| `lib/system/system_utils.dart:1-4` | import 无分组头 | 读 |
| `lib/system/system_utils.dart:20-43` | 三个方向设置的 Future 没处理 | 读 |
| `lib/system/system_utils.dart:45-49` | Dartdoc 参数名与实际不符（`:50-55`） | 读 |
| `lib/system/package_info_util.dart:3` | 相对路径 import | 读 |
| `lib/file/file_utils.dart:528-541`、`:642-672`、`:211-227` | `void` 异步函数没有 try/catch，异常成为未捕获异步错误 | 读 |
| `lib/file/file_utils.dart:716-720` | `getFileName` 传 Windows 路径 `C:\a\b.txt` → 得到 `C:\a\b`（切错位置且丢了扩展名） | 实跑 |
| `lib/file/file_utils.dart:623` | `zipFiles` 的 `unawaited(encoder.close())`：紧跟着读归档完整（5 个条目、结尾标记正常）。不算缺陷，加 `await` 只为让写入错误可见 | 实跑 |
| `lib/file/file_utils.dart:46` | 公开非常量 `TAG` | 读 |
| `lib/file/file_utils.dart:249`、`:285` | `fileMode` 参数未使用 | 读 |
| `lib/file/file_utils.dart:277-279` | `fileExist` 吞异常不记日志 | 读 |
| `lib/file/file_utils.dart:180`、`:192` | `createDir` 与 `createDirSync` 命名反了 | 读 |
| `lib/file/file_utils.dart:473-475` | `readFile` 并不读内容 | 读 |
| `lib/file/file_utils.dart:454-468` | 取平台目录的样板代码重复 4 次；Android 分支 `:459`、`:463` 没有保护 | 读 |
| `lib/file/file_utils.dart:167-177` | `_validatePathSegment` 抛的 `ArgumentError` 被调用方 catch（如 `:150-153`）吞成 null | 读 |
| `lib/file/file_utils.dart:10` | `// Flutter imports:` 头下放的是 path / path_provider 包 | 读 |
| `lib/storage/sp_util.dart:220-224` | 同步 getter 不触发初始化自愈 | 读 |
| `lib/storage/sp_util.dart:111`、`:184` | 日志字符串引号没闭合 | 读 |
| `lib/storage/sp_util.dart:134`、`:125-127` | 文档说可存 List / 基本类型，`getObject` 只按 Map 解码 | 读 |
| `lib/storage/sp_backup_io.dart:57`、`:82` | 备份写入非原子 | 读 |

### log_collector 其余

| 位置 | 现象 | 证据 |
|---|---|---|
| `lib/log_collector/log_storage.dart:416-420` | 清理过期不等待；`:427-429`、`:446` 定时器 `unawaited` | 读 |
| `lib/log_collector/log_storage.dart:94`、`:214`、`:364` | 文件名只在这三处计算，跨午夜不换文件（与 `:23`「按日」不符） | 读 |
| `lib/log_collector/log_storage.dart:190` | 归档名精确到秒，同一秒两次轮转会撞名 | 读 |
| `lib/log_collector/log_storage.dart:406-421` | `cleanupExpiredLogs` 不排除当前文件 | 读 |
| `lib/log_collector/log_output.dart:1` | `dart:developer` import 排在分组头之前 | 读 |
| `lib/log_collector/log_output.dart:387` | `BatchLogOutput` 用 `debugPrint` | 读 |
| `lib/log_collector/log_output.dart:352`、`:393-398` | dispose 后再 output 不报错 | 读 |
| `lib/log_collector/log_output.dart:133-137`、`:328-332` | 构造参数不校验 | 读 |
| `lib/log_collector/view/log_viewer_data.dart:25` | 每次刷新都 `getAllLogs()`（全量解析在 `lib/log_collector/log_storage.dart:291-342` 的 `_getLogsFromFiles`），加载后才过滤（`lib/log_collector/view/log_viewer_data.dart:39-47`） | 读 |
| `lib/log_collector/view/log_viewer_data.dart:55-61` | `_stableKey` 按内容去重，同毫秒两条内容相同的真实日志被合并（注释 `:27-29` 说明是有意的） | 读 |
| `lib/log_collector/view/log_viewer_panel.dart:195-196` | 关键字区分大小写 | 读 |
| `lib/log_collector/view/log_viewer_panel.dart:244-246` | 每行 `IntrinsicHeight` | 读 |
| `lib/log_collector/log_collector_config.dart:65-66` | 文件上限 10MB × 10 | 读 |
| `lib/log_collector/view/log_viewer.dart:214-220`、`:317-327`、`:347-359` | 写死的 UI 尺寸和颜色 | 读 |
| `lib/log_collector/view/log_viewer.dart:53` | 重试 300 帧 | 读 |
| `lib/log_collector/view/log_viewer.dart:88` | `addOutput` 返回的 Future 未处理 | 读 |
| `lib/log_collector/view/log_viewer_panel.dart:173-184` | 导出 catch-all（`_exportLogs()`，`catch (_)` 在 `:180`） | 读 |
| `lib/log_collector/view/log_viewer_entry_tile.dart:173` | 写死字体名 `'monospace'` | 读 |
| `lib/log_collector/log_collector_helper.dart:159-188` | `network` 没有脱敏钩子；`_truncate`（`lib/log_collector/log_collector_helper.dart:221-223`）按 code unit 截断，可能切碎 emoji | 读 |
| `lib/log_collector/log_entry.dart:160` | `fromJson` 遇到坏时间戳直接抛 | 读 |
| `lib/log_collector/log_entry.dart:2` | `2025/01/XX` 占位 | 读 |
| `lib/log_collector/route_log_observer.dart:78-79` | route 为 null 时标签是 `Null` | 读 |
| `lib/log_collector/view/log_viewer_panel.dart:298` | 悬浮球没有 `Semantics` 标签（view/ 下 0 命中；仅这一处有 `tooltip: '导出日志'`） | 读 |
| `lib/log_collector/log_collector_helper.dart:1-5`、`lib/log_collector/log_collector_config.dart:1`、`lib/log_collector/log_collector.dart:9-13`、`lib/log_collector/route_log_observer.dart:7-8`、`lib/log_collector/view/log_viewer_entry_tile.dart:4-5`、`lib/log_collector/log_interceptor.dart:1-5`、`lib/identifier/random_utils.dart:1` | import 分组头不统一 | 读 |

### example / 文档 / pubspec（轻微，列条目）

- `example/lib/log_collector_usage_example.dart:166` 初始化没 await 也没 try/catch（对比 `example/lib/demos/log_demo.dart:34-42`）。
- `example/lib/log_collector_usage_example.dart:200-207` 导出无 try/catch。
- `example/lib/demos/network_log_demo.dart:99` 点击即请求 httpbin.org。
- `example/lib/demos/crypto_demo.dart:1-9` import 分组顺序 Package → Flutter → Project。
- `test/regex/regex_wave_e_test.dart:1-17` 英文头注释（未提交 WIP）。
- `pubspec.yaml:2` description 是 `"Flutter Utils."`。
- `pubspec.yaml:19`「路劲操作库」错字。
- example 的 `print` 是项目有意放开（`example/analysis_options.yaml:23-24`），不计入问题。

## 五、测试覆盖缺口

- test/ 下 0 命中的公开符号（10 个）：`isQQ(`、`isStrongPassword(`、`analysisKeyEvent(`、`serialNumber`、`thousandSeparatedFormat`、`hideNumber(`、`formatDigitPattern(`、`.reverse()`、`writeBytes(`、`exportLogs(`。
- 只覆盖部分分支：`generateV5(` 8 处调用全在 dns 命名空间；`isWeek(` 4 处只测了 0 和 null；`getBusinessDate(` 12 处调用无 UTC 输入；`DebugPrintInterceptor` 类型名只出现 1 次且是注释（`test/log_collector/log_output_wave_a1_test.dart:188`）。
- 断言偏弱：`test/cutils_barrel_test.dart:26-27` 只断言 `isNotNull`；`test/net/net_util_wave_c2_test.dart:109` 是 `expect(true, isTrue)`。
- 1 条 skip（`test/storage/sp_util_init_selfheal_test.dart:91`，仅 Windows）。
- 574 条全绿的同时 P0 四条都能复现——现有测试都在验证正常路径，失败路径基本没碰。

## 六、未验证项 ❓

| 项 | 怎么验 |
|---|---|
| Win11 24H2+ 是否还有 WMIC | Windows 实机 `where wmic` |
| Windows 上鼠标能否拖动日志悬浮球（用的是 `onPan` 族回调） | Windows 实机拖动 |
| `REGEX_USERNAME` 的后行断言在 Web 能否编译 | `flutter run -d chrome` 调 `isUsername` |
| `exportLogs()` 导出文件是否双份 | example 真机导出后数行数 |
| P0-1 在「归档被占用、磁盘满」下的表现 | Windows 实机把归档设只读；磁盘满用小容量虚拟盘复现探针 B |
| release 包是否同样自激 | 打 release 包复现探针 B |
| P0-3 对真实崩溃 SDK 的影响 | example 接 Sentry 或 Crashlytics 后抛异步异常，看是否上报 |

其余标【读】的条目都是读码结论，未运行。

## 七、做得好的地方

- 静态分析双零告警（根工程与 example），lint 规则严格，测试数量充足（574 条全绿）。
- Dartdoc 覆盖面广，中英双语。
- `FileLogOutput` 的轮转失败处理（`lib/log_collector/log_output.dart:194-207`）是对的，可作为 P1-5 的参照。
- 拦截器停止时还原宿主处理器有测试覆盖。
- `zipFiles` 的 `close` 虽未 await，实测归档完整。

## 八、沉淀候选

6 条，均为闸类、未落盘，待 `/crules-flutter:distill` 过闸：

1. 失败路径用 `debugPrint` 会与拦截器成环。
2. 接管 `PlatformDispatcher.onError` 必须链式转发。
3. `getAllLogs` 合并去重应靠自增序号。
4. `keyId > 255` 会滤掉全部小键盘键。
5. `generateV5` 缓存键要带命名空间。
6. `archive` 的 `close` 未 await 仍完整（纠正一次误判）。

## 九、裁决区（需求方逐条裁决后回填 ledger）

### 1. P0-3 运行期是否转发、返回值怎么定

- 位置：`lib/log_collector/log_interceptor.dart:131-141`。
- 原文：`return true; // 返回true表示已处理`（`lib/log_collector/log_interceptor.dart:140`；完整函数见 P0-3 代码段）。
- 建议：先 `_previousPlatformOnError?.call(error, stack)` 再采集。返回值倾向取原处理器的返回值，没有原处理器时返回 `true`（行为变化最小）；返回 `false` 则交回 Dart 默认行为。
- 待裁决：是否采纳「先转发再采集」；返回值取哪种口径。

### 2. writeString / writeBytes 的默认模式

- 位置：`lib/file/file_utils.dart:365`、`:389-391`。
- 原文：`mode: fileMode ?? FileMode.append,`。
- 建议：若是有意的追加语义，文档补「默认追加」；若不是，改 `FileMode.write` 与 `lib/file/file_utils.dart:493-504` 的两个兄弟方法对齐，并在 CHANGELOG 标行为变更（会改变现有调用方的结果）。
- 待裁决：追加是否是有意语义。

### 3. isQQ 是否要求整串匹配

- 位置：`lib/regex/regex_utils.dart:191-193`。
- 原文：`return matches(RegexConstants.REGEX_QQ_NUM, input);`（`matches` 即 `RegExp(regex).hasMatch(input)`）。
- 建议：加首尾锚点，与 `isMobileExact` 口径一致（行为收窄，需确认没有下游依赖子串匹配）。
- 待裁决：是否收窄。

### 4. randInt 是文档对还是实现对

- 位置：`lib/identifier/random_utils.dart:53-57`。
- 原文：文档 `/// Generate a random number between start and end inclusive.` 与实现 `return _random.nextInt(end) + start;`。
- 建议：倾向保留实现、把文档改成「[start, start+end)」，并对 `end <= 0` 给明确错误（改实现是破坏性变更）。
- 待裁决：改文档还是改实现。

### 5. randomString 默认长度随机是否有意

- 位置：`lib/identifier/random_utils.dart:21-28`。
- 现状：不传 `length` 时长度随机（实测最长 1023、出现过空串）；字符集没有数字和大写字母。
- 建议：若无意，给固定默认长度（如 16）；字符集是否要含数字和大写一并定。
- 待裁决：默认长度与字符集。

### 6. NetworkLogOutput 去留

- 位置：`lib/log_collector/log_output.dart:274-303`。
- 原文：`// TODO: 实现网络输出逻辑`（`lib/log_collector/log_output.dart:300`）。
- 建议：三选一——实装；标 `@Deprecated` 并在文档写明未实现；从 barrel 导出面移除（破坏性，需升版本）。
- 待裁决：三选一。

### 7. 修复排期

- 位置：`CHANGELOG.md:5`（0.6.0 未发布段）。
- 建议：P0 四条随 0.6.0 修。P1 里营业日（P1-1）、UUID v5（P1-2）、小键盘（P1-3）对 POS、云店场景影响直接，建议同批；其余排期。
- 待裁决：批次划分。

| # | 事项 | 建议 | 待裁决 |
|---|---|---|---|
| 1 | P0-3 转发与返回值 | 先转发再采集；无原处理器返回 true | 采纳与否、返回值口径 |
| 2 | writeString / writeBytes 默认追加 | 改 FileMode.write 或补文档 | 追加是否有意 |
| 3 | isQQ 整串匹配 | 加首尾锚点 | 是否收窄 |
| 4 | randInt 范围 | 改文档＋明确报错 | 改文档还是改实现 |
| 5 | randomString 默认长度 | 固定默认长度；字符集一并定 | 默认值 |
| 6 | NetworkLogOutput 去留 | 实装 / 标废弃 / 移出导出面 | 三选一 |
| 7 | 修复排期 | P0 ＋ P1-1/2/3 随 0.6.0 | 批次划分 |

## 附：探针与复跑方法

```bash
# 测试探针（4 个）
(cd /Users/chuxiong/AndroidStudioProjects/flutter/cutils && flutter test /tmp/cutils_review/probe_logloop_test.dart)
(cd /Users/chuxiong/AndroidStudioProjects/flutter/cutils && flutter test /tmp/cutils_review/probe_misc_test.dart)
(cd /Users/chuxiong/AndroidStudioProjects/flutter/cutils && flutter test /tmp/cutils_review/probe_archive_test.dart)
# 脚本（2 个；datetime 换时区加前缀 TZ=America/New_York）
dart --packages=/Users/chuxiong/AndroidStudioProjects/flutter/cutils/.dart_tool/package_config.json /tmp/cutils_review/probe_datetime.dart
dart --packages=/Users/chuxiong/AndroidStudioProjects/flutter/cutils/.dart_tool/package_config.json /tmp/cutils_review/probe_ipv4.dart
# 机械基线
flutter analyze
(cd example && flutter analyze)
flutter test
```

探针与脚本仍在 `/tmp/cutils_review/`（4 个测试探针 + 2 个脚本），重启后可能被系统清掉；原始输出留档在 `/tmp/cutils_review/_orig_tool_results.txt`。
