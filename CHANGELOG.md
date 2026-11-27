# CHANGELOG

本文件记录 `cutils` 的发布变更。

## 0.6.2 — 打包面修复（.pubignore 排除 build 缓存与内部分发面）

* chore: `.pubignore` 新增 `build/`（flutter test 缓存 dill，未压缩 55 MB
  ——0.6.0/0.6.1 包体 17 MB 的主体）、`checklist.md`（含 `.crules-base`
  孪生）与 `进阶/`——内部分发面文档此前随包公开（publish 只 honour
  `.pubignore`，不认 `.gitignore`）；无代码变化

## 0.6.1 — pana 修复批（satellite 穷尽分支 / await 收尾 / 依赖下限收紧）

* fix: `NetUtils` 穷尽 switch 补 `ConnectivityResult.satellite` 分支
  （"卫星网络"）——该枚举成员于 connectivity_plus_platform_interface 2.1.0
  新增，缺失时 pana / 下游 analyze 报 non_exhaustive_switch_statement
  （pub.dev 0.6.0 评分实证）；同时 pubspec 显式声明
  `connectivity_plus_platform_interface: ^2.1.0` 锁传递依赖下限（降级解析
  复现实证：缺声明则下游解析到 2.0.1 即编译错）
* fix: `SpUtils._put` try 内真正 await 写入——**行为变化**：写入失败现在
  被捕获并返回 `false`，原先 Future 未 await、异常直接抛给调用方
* fix: `FileUtils.zipFiles` await `ZipFileEncoder.close()`——**行为变化**：
  archive 3.6+ 的 close 为异步收尾（中央目录写完 zip 才完整），原先未等待
  即返回；本条配合 archive 约束下限收紧才成立
* chore: archive 约束下限 `^3.3.7` → `^3.6.1`（close() 自 3.6 线起返回
  `Future<void>`，经降级轮实测约束内无兼容写法：void 赋予
  dynamic / FutureOr 皆报 use_of_void）

## 0.6.0 — 吸收 TimeUtils 四件能力（时长拆解 / 模式解析 / 上下午 / 生肖星座）＋ DebounceUtils 防抖节流 ＋ 全工程评审批 1 修复

* feat: `DebounceUtils` 防抖节流工具（顶层单例 `debounceUtil`，实例类可自建
  作用域）——`canRun` 防连点门（throttle 前沿：首调放行并锁冷却窗，窗口内
  同 key 拒绝，默认 1000ms 对齐 Blankj DebouncingUtils）＋ `debounce` 输入
  防抖（尾沿：静默满时长执行最后一次回调，默认 500ms）＋ `cancel`（单 key
  双清）＋ `clear`（全清，测试隔离用）。Timer-map 实现（零第三方依赖，仅
  dart:async；key trim 后为空 / duration 为负抛 ArgumentError；key 为全局
  命名空间，取名建议带场景前缀防互斥）。方案与评审记录见
  `docs/superpowers/specs/2026-11-25-debounce-utils-design.md`。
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
* feat: `RegexUtils.isMobileExact` 新增可选 `newSegments` 参数 —— 静态正则
  未命中时按业务传入的新号段动态校验（11 位纯数字前提保留）
* feat: `RegexUtils.getMatches` —— 返回正则在输入中的全部匹配项列表
* fix: `LogStorage` 失败路径加固 —— 存储失败与轮转失败日志由 `debugPrint`
  改 `dart:developer` log（切断「存储失败 → debugPrint 被拦截器回收 → 再
  存储失败」的内存回环）；轮转时坏 sink 先置空再 flush/close（防日志写进
  已关闭 sink）、旧文件单条删除失败不阻断轮转、新文件簿记必达
* fix: `getAllLogs` / `exportLogs` 内存与文件结果重复 —— `LogEntry` 新增
  `seq` 自增序号（collector 入队时分配，微秒时间戳基址防跨会话撞号），
  合并时按序号去重；旧版本落盘条目（无 seq）不参与去重、照常保留
* fix: `ExceptionInterceptor` 的 `PlatformDispatcher.onError` 处理器先转发
  给宿主已注册的处理器再采集，返回值取原处理器结果（原先恒返回 true 会
  吃掉宿主判定）；未注册时保持返回 true
* fix: `LogCollector.initialize` 失败回滚 —— 存储/拦截器启动抛错时停掉已
  启动拦截器、移除本次新增的输出器与拦截器、还原 config/storage 后 rethrow，
  不再遗留「半初始化」状态（重试不再重复注册）
* fix: `DateTimeUtils.getBusinessDate` UTC 输入按本地时区折算后再比对日切线
  （日切线是本地墙钟语义；未提供 cutoffTime 时行为不变）
* fix: `UuidUtils.generateV5` 缓存键改 `namespace|name` 复合键（原先只按
  name 缓存，不同命名空间同名请求会串台返回错误 UUID）；缓存上限 1024、
  超出逐出最旧
* fix: `KeyboardUtils.analysisKeyEvent` 小键盘识别 —— numpad0-9 / 运算键
  的 keyId 在高位区（>255），原先被高位过滤直接返回空串；现高位分支先做
  小键盘解析（character → 物理键映射）再放弃

## 0.5.0 — 日志查看器（悬浮球 + 面板）

* feat: 日志查看器（悬浮球 + 面板）——新增 view/ 系列与 RouteLogObserver，
  经 log_collector_export.dart 进入顶层 barrel 导出面（新增公开符号：
  attachViewer / LogViewerController / loadViewerLogs / ViewerBridgeOutput /
  LogViewerPanel / LogViewerPanelState / LogViewerEntryTile / LogViewerTheme /
  RouteLogObserver）
* feat: LogCollectorHelper.network() 统一网络打点（statusCode 推导级别、extra 恒六键）
* feat: LogSource 枚举新增 route 值（不调用新 API 的下游零感知）
* feat: **`FileLogOutput` 占位类实装**（原构造抛 `UnimplementedError`，现为
  可用文件输出器；签名不变：`filePath` / `maxFileSize` / `maxFileCount`）——
  逐行追加写入（`entry.toString()` 文本行，非按行解析格式）、惰性打开
  IOSink（父目录自动递归创建）、内存字节跟踪、超 `maxFileSize` 轮转归档
  （`_yyyy-MM-dd_HHMMss` 时间戳后缀、无扩展名路径不拼悬空点）、超
  `maxFileCount` 按 `基名_` 前缀精确删最旧、dispose 防御、错误经
  `developer.log` 上报（不走 debugPrint，避免与默认 DebugPrintInterceptor
  回环）。两点注意：**web 平台整个 `log_output.dart`（含
  ConsoleLogOutput / BatchLogOutput）因 `dart:io` 不可编译**；**无周期
  flush**（仅轮转与 dispose 刷盘，进程异常终止可能丢尾部缓冲日志）。

## 0.4.0 — 吸收 saas_pos 六件能力（版本比较 / 局域网 IPv4 / 脱敏族 / 营业日 / SP 自愈 / SHA·HMAC）

自 saas_pos_smart_edition（收银端）按「能力吸收、重写」落地六件（非文件拷贝：
全部按本仓基线重写，静默吞错改为显式抛错，私有益处收敛为通用工具）：

- **新增 `lib/system/version_utils.dart`**：`VersionUtils.compare` / `isNewer`
  ——点分版本号三态比较（v/V 前缀剥离、逐段数值序、尾零等价 `1.0 == 1`、
  缺段视为更小）；空输入抛 `ArgumentError`（原实现静默返回 false）。不解析
  预发布标签（`1.0.0-beta` 与 `1.0.0` 视为相等）。
- **新增 `lib/net/lan_utils.dart`**：`LanUtils.getPreferredLanIpv4`
  ——首选局域网 IPv4（192.168 > 10 > 172.16-31 > 其它；环回 / APIPA 排除，
  虚拟网卡降权不排除）；无网返回 `null` 不抛错。web 不可用（`dart:io`）。
- **`StringExt` 脱敏族升级**（`lib/ext/string_ext.dart`）：
  - `maskMobile` 分级脱敏（≥10 位前 3 后 4 / 7-9 位前 2 后 2 / 4-6 位前 1
    后 1 / <4 位原样；国家码前缀保留并以空格拼回；按纯数字位定级）。
    **行为变化**：旧实现仅 11 位生效、其余原样返回（不脱敏泄露），非 11 位
    输入现在会被分级脱敏；且掩码体改为按纯数字重建，原串中的非数字字符
    （如 `-` 分隔符）不再保留——11 位含杂质的输入输出同样变化；
  - 新增 `maskMobileOr` / `maskMiddle` / `maskMiddleOr`（保留头尾通用脱敏，
    负参抛 `ArgumentError`）。
- **`DateTimeUtils.getBusinessDate`**（`lib/datetime/date_utils.dart`）：营业
  日归属——按 `"HH:mm:ss"` 日切线把结账时刻归属到营业日锚点时刻（返回截止
  时刻非日界 00:00）；无截止线返回原值；截止线非法抛 `ArgumentError`
  （原实现静默吞错）。
- **Windows SP 文件自愈**（`lib/storage/sp_util.dart` + `sp_backup_io.dart` /
  `sp_backup_none.dart`）：`SpUtils.init()` 成功后备份
  `shared_preferences.json`，失败时先校验备份（合法 JSON 对象）再回写恢复
  （先校验后替换，失败保现场），rethrow 语义不变；备份 / 恢复 IO 失败仅记
  日志。**平台面变化**：sp_util 经条件 import 引入 `dart:io`（web 走 no-op
  stub，备份 / 恢复入口在 web 上为空操作）；非 Windows 平台 no-op。文件
  布局与 shared_preferences_windows 2.4.1 默认实现耦合。
- **`CryptoUtils` 新增摘要 / 签名**（`lib/crypto/crypto_utils.dart`）：
  `encodeSha256`（hex 小写）、`encodeHmacSha1` / `encodeHmacSha256`
  （utf8 编码，默认 hex 小写，`base64: true` 返回标准 base64）。

## 0.3.0 — 吸收 YCFlutterUtils 三件能力（byte / 元转分 / 校验族）

自 YCFlutterUtils 按「能力吸收、重写」落地三件（非文件拷贝：源实现为
pre-null-safety 代码且带缺陷，本批全部按本仓基线重写并修正）：

- **新增 `lib/byte/` 字节工具模块**（零第三方依赖，仅 `dart:typed_data` /
  `dart:convert`）：`ByteUtils`——可读字符串 ↔ `Uint8List`（hex/dec，值域
  校验拒绝超 `0xFF` token，不做静默截断）、base64 互转、克隆 / 判等与
  截取 / 拼接 / 插入 / 删除窗口操作（越界钳制，不修改入参）；`ByteWord` /
  `ByteDoubleWord`——16 / 32 位整数按显式 `Endian` 序列化拆装。
- **`MoneyUtils.changeY2F(String) → int` 元转分**：与 `changeF2Y` 对称，
  Decimal 全程不经 `double`（2^53 边界外不丢精度）；无法解析、非整分、
  换算分值超出平台 int 范围均抛 `ArgumentError`。
- **`RegexUtils` 新增 15 个校验方法与配套 `REGEX_*` 常量**：文件类型族 11
  （isImage / isAudio / isVideo / isTxt / isDoc / isExcel / isPpt / isApk /
  isPdf / isHtml / isVector——扩展名启发式，双端锚定 + 转义分隔点，大小写
  不敏感）、哈希格式族 3（isMD5 / isSHA1 / isSHA256——仅格式校验，非校验
  和；支持冒号分隔形态）、`isHexadecimal`（裸十六进制串，与 `isHexColor`
  颜色格式语义不同）。

## 0.2.1 — log_collector 条目级压制控制台输出

`LogEntry` 新增 `suppressConsole` 标志（默认 `false`，既有行为不变）：置 `true`
的条目照常进入采集管线（内存 + 文件，`getLogs` / `export` 可查），仅分发时跳过
控制台类输出器——适合 release 下低值 / 高频日志留档不刷屏。

- `LogCollectorHelper` 六个级别方法（`log` / `debug` / `info` / `warning` /
  `error` / `fatal`）新增同名可选参数透传。
- `LogOutput` 基类新增 `isConsole` 契约 getter（默认 `false`）：向控制台写入的
  自定义输出器须 override 为 `true`；包装 / 委托型输出器须转发
  `delegate.isConsole`（`ConsoleLogOutput` / `BatchLogOutput` 已内置正确实现）。
- 语义边界：不追溯拦截来源已上控制台的原始输出（如 `debugPrint` 原始打印）；
  标志仅进程内路由有效，不进 `toJson` 持久化。
- 方案经独立评审闭环，记录见 `docs/评审-plan-log-suppress-console.md`；新增
  15 个测试用例（`test/log_collector/log_collector_suppress_console_test.dart`）。

## 0.2.0 — 命名统一（破坏性）

全部工具类后缀统一为 `*Utils`（21/21），消除 Util/Utils 双轨与两处拼写不规范。
**文件名与 import 路径不变**；顶层小写实例（`spUtil` / `netUtil` / `eventBus` /
`deviceInfo` / `packageInfoUtil` / `logger`）不变；**不保留旧名别名**（pre-1.0
且无存量下游，留别名只会延长双轨）——按旧名调用的下游按下表改名调用点即可。

| 旧类名 | 新类名 |
|---|---|
| `UUIDUtils` | `UuidUtils` |
| `KeyBoardUtils` | `KeyboardUtils` |
| `NetUtil` | `NetUtils` |
| `TimerUtil` | `TimerUtils` |
| `SpUtil` | `SpUtils` |
| `TimelineUtil` | `TimelineUtils` |
| `DeviceInfoUtil` | `DeviceInfoUtils` |
| `EventBusUtil` | `EventBusUtils` |
| `PackageInfoUtil` | `PackageInfoUtils` |

### 文档

- 各工具模块头补依赖标注（平台插件面显式标出，提醒下游集成 / 打桩成本）与
  `log/` ↔ `log_collector/` 双轨定位说明；`log_collector` 经 `log_storage` 依赖
  `path_provider` 一并显式化。

## 0.1.0 — 重构与质量提升（破坏性）

由 plugin 包重组为纯 Dart/Flutter 工具库，全面整理目录结构与公开 API，并修复一批高危 bug。
**pre-1.0 版本，API 可能随版本演进。**

### 重构 / 结构

- 由 plugin 包降级为普通 Dart/Flutter 包（移除 `method_channel` / `platform_interface` /
  `android` / `ios` / plugin 脚手架与脚手架测试，中和 `example`）。
- 新增顶层 barrel `lib/cutils.dart`，一行导入即可使用全部核心工具：
  `import 'package:cutils/cutils.dart';`。
- 目录重组：
  - `date/` + `time/` → `datetime/`
  - `encrypt/` → `crypto/`
  - `sp/` → `storage/`
  - 解散 `utils/` grab-bag → `event/` + `ui/` + `identifier/`
  - `text/` 拆入 `ui/` + `ext/`
- 移除硬件相关死代码：`scanner/`、`system/serial_util`（延期到独立子包 `cutils_pos`）。
- 清理死依赖与 pubspec plugin 段；移除 `dartx`（仅剩一处 `.filter` 用法，
  已改为 `dart:core` 的 `where`；`StringExt.isNullOrEmpty` 与其同名扩展的
  语义冲突随之消除）。

### API 风格（无状态工具转静态类）

下列无状态工具由「实例 + 单例」改为「静态类」，调用点 `xUtils.foo()` → `XUtils.foo()`：

- `NumUtils`、`DateTimeUtils`、`CryptoUtils`、`JsonUtils`、`RandomUtils`、`UUIDUtils`、
  `KeyBoardUtils`、`RegexUtils`、`MoneyUtils`。

保留实例单例（有状态）：`spUtil`、`logCollector`、`eventBus`、`netUtil`、`deviceInfo`、
`packageInfoUtil`、`logger`。

### 重命名

- `NumUtils` 的 `*Dec` / `*DecString` 精确计算族（`addDec` / `subtractDec` /
  `multiplyDec` / `divideDec` / `remainder` 及对应 `*DecString`）返回类型由
  `Decimal?` 改为 `String?`（十进制字符串）——`Decimal` 收回为内部实现，
  不再暴露在公开签名（下游无需直接依赖 `decimal` 包）。失败语义不变
  （解析失败 / 除零仍返回 `null`）。
- `SpUtil.init()` 返回类型由 `Future<SharedPreferences?>` 改为 `Future<bool>`
  （成功返回 `true`，失败抛出）——`SharedPreferences` 对象不再外泄到公开签名，
  需要原始实例时仍可用 `getSp()`。
- `moneyFormatWithUnit`（`StringExt` / `DoubleFormating` 两处）改走 `Decimal`
  运算（与 `formatMoney` 同策略），大额输入（2^53 边界附近）不再丢精度；
  `Decimal` 无法解析的异形输入回退旧 double 路径，行为兼容。
- `DateUtils` → `DateTimeUtils`（避开 Flutter SDK 的 `DateUtils` 同名）。
- `EncryptUtils` → `CryptoUtils`。
- `printJson` → `logJson`（保留 `@Deprecated` 别名）。
- `putObject` → `putJsonable`（保留 `@Deprecated` 别名）。
- `TimerUtil.updateTotalTime` → 纯 setter（不再隐式重启），新增 `restart()` 承接旧行为。

### 语义 / 行为变更

- **正则**：`REGEX_INTEGER` / `REGEX_FLOAT` 等全锚定（`"123abc"` 不再误判）；
  `REGEX_EMAIL` 改非回溯模式 + 254 上限（更宽松、抗 ReDoS）；`isURL` / `isIP` 全锚定；
  `isNumeric("123.")` → `false`；`isJSON` 收紧为仅对象 / 数组。
- **数值**：`NumUtils.*Num()` 遇非有限输入抛 `ArgumentError`（原静默返回 `0.0`）；
  `divideDec(1, 3)` 不再抛异常。
- **金额**：`MoneyUtils.changeF2Y*` 遇非法 / 溢出抛 `ArgumentError`（原裸 `FormatException`）；
  大额精度改 Decimal 直格式化。
- **加解密**：`CryptoUtils.xorBase64*` 编码改为原始 UTF-8 字节 base64
  （原 code-unit 路径对代理对输入会抛）；`CryptoUtils.encodeMd5File` 改流式字节
  （原读字符串破坏二进制 hash）。
- **文件**：`createFileFromBase64` 抛类型化 `InvalidBase64Exception`。
- **系统**：`KeyBoardUtils.closeKeyBoard` 不再隐藏系统 UI（移除 immersive 副作用）；
  `NetUtil`：Windows 不再硬编码在线、蓝牙计为在线、多结果聚合（任一非 `none` = 在线）。
- **扩展**：`double_ext.percentFormat` 改为 ×100；`object_ext.isNullOrBlank` 不再把 `0`
  当空；`int_ext.currencyFormatWithSymbol` 去符号后空格；`string_ext.formatMoney` 整元不再
  追加 `.0`。
- **日期时间**：`DateTimeUtils.nextMonth` 返回 `DateTime`（原 `int`）；`getYesterday` 改日历日
  （DST 正确）；`isToday` / `isWeek` 不再把 `ms == 0` 当「无值」。
- **JSON**：`JsonUtils.encodeObjectList([])` 返回 `"[]"`（原 `null`）。

### 删除（未用，0 调用方）

- 14 个 lowercase 正则常量（email / url / hexadecimal / vector / image / audio / video /
  txt / doc / excel / ppt / apk / pdf / html）。
- `net/url_utils.dart`（空 `UrlUtils`）。
- `ext/bool_ext.then`。
- `TimelineInfo.weeks`。

### 修复的高危 bug（简列）

- **log_collector**：FlutterError 递归 / 轮转空操作 / Timer 泄漏 / dispose 不释放 outputs /
  队列无上限 / init 竞态 / ConsoleLogOutput 用 `print`。
- **file_utils**：`readBySink` 空返回 / `cleanExpiredLog` 用 `.millisecond` 致随机删 / 多处
  未 await / `deleteLog` 忽略 `saveDays` / 路径穿越 / `getFileList`·`deleteLog` 枚举日志改
  后缀匹配 + 排除目录链接（原子串匹配会误收 `*.log.bak` 与名为 `*.log` 的目录，zip 压缩
  目录即抛）/ `cleanLog` 排除目录链接（原空 `*.log` 目录会被静默删除）/ 过期判定
  `ctime` 改 `mtime`。
- **datetime**：SSS 毫秒格式 / `isToday` isUtc / 倒计时漂移 / `Future.delayed` 不取消。
- **system**：`winUniqueIdentifier` 混入 `DateTime.now` / `navigationBarHeight` 算式。
- **ext**：千分位负数 / `TextPainter` 不 dispose / sp 把 value 打进日志（PII）。

## 0.0.1

初始占位版本（plugin 脚手架）。
