# 方案评审：FileLogOutput 占位类实装（对照 LogStorage 行为面）

> 评审纪律声明：本席只评审、不修改被评审方案与任何代码；只输出发现与建议。全部 file:line 均出自本会话实读/grep 结果。已裁定需求边界（范围只 FileLogOutput、行格式 toString 文本、签名不变、参照 LogStorage）作为评审前提，不重议。本文档由主控原样落盘 `docs/评审-plan-file-log-output.md`。

## 一、真实性核对结果

| 方案声称 | 实际核对 | 结论 |
|---|---|---|
| log_output.dart:85-120 占位类（构造抛 UnimplementedError） | 85 行 doc 开始，89 类声明，99-108 构造抛 UnimplementedError，output(111-114)/dispose(117-119) 为 TODO；签名 filePath(required)/maxFileSize=10*1024*1024/maxFileCount=10 | 属实 |
| log_storage.dart:100-103 初始大小 | 100-104：exists() → length() 否则 0 | 属实 |
| log_storage.dart:136-142 惰性 sink | 136 doc，137-143 _openSink()：file.openWrite(mode: FileMode.append) | 属实 |
| log_storage.dart:152-165 字节跟踪累加 | 152-155 基于 _currentFileSize 判断，163-165 sink.write + utf8.encode(line).length 累加 | 属实 |
| log_storage.dart:174-221 轮转 | 174 起：flush/close(180-183)→rename 归档(185-197)→lastModifiedSync 排序 take 删(199-211)→重置(213-216)；_archiveSuffix yyyy-MM-dd_HHMMss 在 219-225 | 属实 |
| log_collector.dart:184-186 有 output 异常兜底 | 实际 try 181 / await output.output(entry) 182 / catch 183 / debugPrint 184 / 闭合 185 | 内容属实，行号偏 1-2（发现 #8） |
| package:path 已是本包依赖 | pubspec.yaml:19 `path: ^1.9.0`；log_storage.dart:12 已 import | 属实 |
| README.md:26/32/102/107 四处标注 | 32（架构图 FileLogOutput 行）、102-104（注释说明）、107（注释示例）属实；26 行是 `FileLogInterceptor (文件日志监听)`，与 FileLogOutput 无关 | 三处属实一处错位（发现 #7） |
| example/lib/log_collector_usage_example.dart:35-39 | 实际注释块 35-43（35-36 警告注释、39-43 被注释构造） | 范围略窄（发现 #9） |
| test/log_collector/log_output_wave_a1_test.dart:100-103 | group 100 行，FileLogOutput 抛错断言 101-107；109-115 是 NetworkLogOutput stub 断言（须保留） | 基本属实（发现 #10） |
| 隐含前提：collector 会调 output.initialize | 不成立：log_collector.dart 全文仅 108 行 `_storage?.initialize()`，无任何 output.initialize 调用；output.dispose 有调用（265 行） | 方案「惰性开 sink」设计与该事实兼容，须保持全惰性（发现 #1 依据） |

## 二、更优替代核查（候选扫描）

- 组合 LogStorage（适配 store()）：排除。LogStorage 依赖 LogCollectorConfig、按日 JSON 命名、双份写盘（已裁定避免）；适配层比对照复写更绕。方案理由成立。
- 抽公共轮转器供两者复用：排除。两者轮转实质不同（目录 .json 扫描 vs basePath 前缀匹配、按日名 vs 用户路径归档名）；抽象须动 LogStorage 已验证行为面，超出「只 FileLogOutput」边界，仅两调用方不足抽象阈值。
- 缩减改动面（<4 文件）：不成立。README 标注解除、example 解注、测试改真实行为均为实装必要同步面；测试并入现有文件合理。
- FileLogOutput 拆独立文件（条件 import）：条件候选，仅当发现 #3 被判定不可接受时才需要；不推翻方案主体。

结论：无推翻方案主体的更优解；#1/#2/#3 三处需补决策后方案才算完整。

## 三、行为面覆盖核查（逐类）

- 父目录不存在：未覆盖（发现 #1）。LogStorage 有 dir.create(recursive: true)（log_storage.dart:89-91）；collector 不调 output.initialize，初始化只能全惰性。
- 文件名无扩展名：未覆盖（发现 #5）。path.extension 空串时会拼出尾部悬空点的归档名。
- 归档扫描前缀匹配：未定义（发现 #2）。含误伤风险。
- 跨平台路径：已覆盖（package:path，同目录 rename 无跨设备问题）。
- 并发 output：不适用。分发层逐条 await（log_collector.dart:175-186 for 内 await），单 collector 内天然串行。
- dispose 后再 output：未覆盖（发现 #4）。LogStorage 等价防御是 _currentLogFile == null return（log_storage.dart:147-149）。
- rename 同秒重名：已覆盖（方案风险自述；POSIX 覆盖旧归档 / Windows 抛错后继续，均为 LogStorage 同款既有 quirk）。
- 单条超限写超（>= 写前判断）：不适用。参照同款 quirk，对齐即正确。
- web 平台：已自述但低估波及面（发现 #3）。
- error 条目多行 toString：未识别（发现 #6）。

## 四、逐条发现

| # | 发现 | 级别 | 原因 / 证据 | 建议（只建议，不改） |
|---|---|---|---|---|
| 1 | 漏「父目录不存在」行为。对照清单 7 项均未提目录创建；LogStorage 行为面含 dir.create(recursive: true)（log_storage.dart:89-91）。父目录不存在时 openWrite(append) 抛 FileSystemException → 被方案第 6 条 try/catch 吞掉 → 全部日志静默丢失且无测试覆盖。且 collector 从不调用 output.initialize（log_collector.dart 仅 108 行 _storage?.initialize()），初始化只能惰性 | 中 | 方案「实现方式」表 vs log_storage.dart:89-91 + log_collector.dart:108 | 二选一并写入方案：① 对齐参照——首条 output 前对 File(filePath).parent 递归创建；② Dartdoc 声明「父目录必须已存在，不存在则静默失败」。任一选择都补对应测试 case |
| 2 | 差异 (a)「删旧范围收窄为本 basePath 前缀的归档文件」未定义匹配规则。若实现为 basename.startsWith(baseName)：同目录 myapp.log 会被 /logs/my.log 的前缀误伤误删；当前活跃文件 my.log 自身也命中 startsWith，被计入归档枚举——可能误删活跃文件或计数错乱 | 中 | 方案差异 (a) 原文；log_storage.dart:228-241 扫描粒度是整目录 .json，不能直接平移 | 匹配精确到「basename 以 baseName + '_' 开头」（归档名 = 名_时间戳.扩展名，活跃文件名后直接跟 .，二者可区分），测试矩阵加「同目录无关前缀同名文件不被删」反例 |
| 3 | 风险自述「web 不可用，与 LogStorage 同先例」低估波及面。log_output.dart 当前无 dart:io（import 面：dart:developer/dart:async/flutter/foundation/log_entry），即 ConsoleLogOutput、BatchLogOutput 当前 web 可用（依赖面推断，未实跑 web 编译）；同文件 import dart:io 后 web 上 import 即编译失败，整个 log_output.dart 连带这两个现有类一起 web 不可编译。LogStorage 是独立文件可绕开，log_output.dart 经 log_collector_export.dart:25 导出、拆不开，「同先例」只对 FileLogOutput 自身成立 | 中 | 方案「风险自述」原文；log_output.dart:1-9；log_collector_export.dart:25 | 实施前显式决策：① 接受波及——风险与 README 依赖说明写明「log_output.dart 整文件含 Console/Batch 在 web 不可用」，由需求方确认；② 条件 import 拆分（io 实现 + stub）。不决策就实施 = 隐性收窄 ConsoleLogOutput 平台面 |
| 4 | 漏「dispose 后再 output」防御。方案第 5 条只说 flush + close；LogStorage 等价防御是 _currentLogFile == null return（log_storage.dart:147-149）。只置空 sink 不置 disposed 标志的话，dispose 后 output 会重新 openWrite 继续写盘，违反 dispose 语义 | 低（防御性） | 方案第 5 条 vs log_storage.dart:147-149 | 对齐参照：文件引用/sink 置空 + null check return 或加 disposed 标志；测试补 dispose 后 output 不复活写盘 |
| 5 | 归档名拼接未处理无扩展名路径。path.extension('/logs/app') 返回空串，按「名_时间戳.扩展名」模板产出尾部悬空点。LogStorage 固定 .json 无此问题 | 低 | 方案第 4 条 vs path 包语义 | ext 为空则不拼 .；可归入轮转测试 case（可选） |
| 6 | 「行格式 = entry.toString() 文本行」隐含单行假设，实际 error / stackTrace / extra 非空时 toString 产出多行（log_entry.dart:119-128 三处 \n 分支）。字节计数不受影响（轮转正确），但文件并非严格一行一条；测试「追加写两行」若误用带 error 条目会挂 | 事实纠正 | 方案第 3 条 vs log_entry.dart:109-130 | 测试用无 error 条目；Dartdoc 注明「含 error 条目占多行，非按行解析格式（需按行解析用 LogStorage 的 JSON 行）」 |
| 7 | 受影响文件清单引 README.md:26——26 行是 FileLogInterceptor（文件日志监听），与 FileLogOutput 无关；FileLogOutput 架构图标注在 32 行（方案已列）。真实待改点：32（33 行 NetworkLogOutput 标注保留）、102-104（该注释同时覆盖 NetworkLogOutput，只应删 FileLogOutput 语义、保留其占位警告）、107 | 事实纠正 | README.md:26/32/33/102-104/107 实读 | 清单修正为 README.md:32-33/:102-104/:107，注明「NetworkLogOutput 相关标注全部保留」 |
| 8 | log_collector.dart:184-186 行号偏移：实际 try 181 / catch 183 / debugPrint 184 / 闭合 185。内容确实存在 | 事实纠正 | log_collector.dart:181-185 实读 | 引用修正为 log_collector.dart:181-185 |
| 9 | example 解注范围 35-39 偏窄：实际注释块 35-43。且示例值 filePath: '/path/to/logs' 是目录样式，filePath 契约是文件路径（log_output.dart:90-91「输出文件路径」），原样解注会误导 | 事实纠正 | example/lib/log_collector_usage_example.dart:35-44 实读 | 解注范围改 35-43；示例值改文件路径样式（如 /path/to/logs/app.log） |
| 10 | 测试改造点 100-103 偏窄：FileLogOutput 抄错断言实际 101-107；同 group 的 NetworkLogOutput stub 断言 109-115 必须保留。group 名 'FileLogOutput / NetworkLogOutput stubs'（100 行）转真实测试后语义失配；文件头「Wave A1 — medium-severity fixes」注释也不再匹配混合用途 | 事实纠正 | test/log_collector/log_output_wave_a1_test.dart:1-4/100-115 实读 | 改造点修正为 101-107；group 拆分或改名；文件头注释更新 |
| 11 | 测试矩阵「maxFileCount 删最旧」缺断言语义。LogStorage 语义是 length >= maxFileCount 时删 length - maxFileCount + 1 个最旧（log_storage.dart:203-211），即轮转后归档数 ≤ maxFileCount-1（总数 ≤ maxFileCount），不是「删到剩 maxFileCount 个归档」。断言写错会误判实现错 | 低 | 方案测试矩阵 vs log_storage.dart:203-211 | 断言明确写「轮转后归档文件数 ≤ maxFileCount - 1（或含新文件总数 ≤ maxFileCount）」 |

## 五、总体结论

**技术通过（无高危），3 条中危须消解后方可进实施。**

- 必须修（进实施前）：#1 父目录策略二选一落方案 + 补测试；#2 归档扫描前缀匹配精确定义（baseName + '_'）+ 反例测试；#3 web 波及显式决策（接受并声明，或条件 import 拆分）——三条都是方案完整性缺口，非方向性问题。
- 建议修（实施时随手带上）：#4 dispose 后防御、#5 无扩展名拼接、#11 maxFileCount 断言语义对齐参照。
- 事实纠正（改引用即可）：#6 toString 多行、#7 README 行号 26→32-33/102-104/107、#8 兜底行号 181-185、#9 example 范围 35-43 + 示例值改文件路径、#10 测试改造点 101-107 + group 拆分。

方案主体方向（对照复写 LogStorage 行为面、惰性 sink、内存字节跟踪、同目录 rename 轮转、显式差异 (a)(b)）经核查与参照实现及已裁定边界一致，无更优替代需推翻；未发现范围溢出（4 个受影响文件均在「只 FileLogOutput」同步面内，NetworkLogOutput 维持占位的边界方案已自觉守住）。
