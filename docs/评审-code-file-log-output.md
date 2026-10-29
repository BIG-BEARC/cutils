# Code Review：FileLogOutput 实装 + 工作区未提交变更（2026-10-29）

> 评审范围：工作区 diff（4 文件）+ 7 个未跟踪新文件（log-viewer 任务遗留：view/ 五件、route_log_observer、相关测试），逐行读并对照 log_collector.dart 分发层 / log_interceptor.dart / log_storage.dart / Flutter SDK。
> 证据基线：`flutter analyze` 零 issue；`flutter test test/log_collector` 96 pass / 1 flake（既有 B2 单测隔离跑通过，与本任务无关、与发现 #3 同根因）。
> 纪律：只评审不改码。发现分级为建议，裁决归需求方。

## 一、本任务（FileLogOutput）相关发现

### #1 🔴 debugPrint 回环 livelock —— log_output.dart:162/185/206/254

失败路径 4 处 `debugPrint`，而 `quickInitialize()` 默认启用的 `DebugPrintInterceptor` 会把 debugPrint 捕获回 collector：

```
_ensureSink 失败 → debugPrint → 拦截器收集 → 分发回 FileLogOutput → 再失败 → …
```

每循环一圈做真 IO（exists/create/openWrite），刷爆 storage/console、饿死真实日志。**ConsoleLogOutput 用 `developer.log` 正是为避开这个（log_output.dart:61 注释自证），本实现违反模块自身惯例**。触发场景现实：宿主以不可写路径注册 + 默认拦截器即中招。

**建议**：必修——4 处 debugPrint 换 `developer.log`（与 ConsoleLogOutput 同惯例）。

### #2 🔴 坏 IOSink 永不复位 —— log_output.dart:137-158

`File.openWrite` 把打开错误延迟到 flush/close；测试实跑佐证（坏路径测试中 write() 静默成功、异常 dispose flush 才浮出）。已打开的 sink 在磁盘满/权限丢失后：`_ensureSink` 因 `_fileSink != null` 短路 → output 持续写进坏 sink（条目静默丢、计数照加）→ 每次轮转 flush 先抛、close 不执行、`_fileSink` 永不清空 → **此后所有日志永久静默丢弃**，且每条再喂 #1 的回环。

**建议**：修——flush/close 抛错时置空 `_fileSink`（下条 output 走 `_ensureSink` 自愈重开）+ 轮转的 flush/close 包 try/catch；可加 sink.done 错误观察。

### #3 🟡 同秒归档覆盖 —— log_output.dart:201（**已裁定项，维持**）

秒级时间戳 + POSIX rename 静默覆盖：同秒两次轮转毁掉前一归档。**与 LogStorage 逐字同款 quirk，方案评审 R1/终审已裁定「对齐参照」，ledger 已记**。佐证：既有 LogStorage 孪生测试 B2 全量跑偶发 flake（同根因，隔离跑通过）。维持报备。

### #4 🟡 `基名_` 前缀误伤现实场景 —— log_output.dart:221（**已裁定项 R6，维持**）

reviewer 给出比终审 R6 更尖的触发：与 LogStorage 同目录且 stem 撞名（LogStorage 文件名 `log_<date>.json`、stem 'log'）——`FileLogOutput(filePath: '<同目录>/log.txt')` 轮转时会删 LogStorage 的活跃/归档文件；同理 `app_export.json` 挨着 `app.log` 也会被删。**本质仍是终审 R6 已裁决的前缀匹配残余（同参照粗糙度、Dartdoc 已声明、ledger 已记「未来增强加时间戳形状校验」）**。维持报备；本场景可作为未来增强的优先依据。

### #6 🟡 rename 失败后计数失步 → 文件可达 ~2× maxFileSize —— log_output.dart:212

rename 抛错（Windows 文件锁等）时旧文件保满 maxFileSize 字节、计数清零续写——下次轮转要再写满才触发。**与 LogStorage 同款**（log_storage.dart:215 同样无条件重置）：对齐参照 quirk，终审第四节已核「旧文件原地续写待下次轮转」语义一致。维持报备。

### #9 🟡 排序内同步 stat + 文件消失中断轮转 —— log_output.dart:227

比较器内 `lastModifiedSync()`：每次轮转 O(n log n) 次 UI 线程同步 stat；文件在 list 与 stat 之间被外部删除则抛错中断 `_rotate`（新 sink 未开、由 output 外层 catch 兜底后下条自愈）。**与参照 log_storage.dart:203-211 逐字同款**。维持报备。

### #10 🟠 CHANGELOG 0.5.0 缺 FileLogOutput 条目 —— CHANGELOG.md:4

公开类从「构造抛 UnimplementedError」翻转为可用文件输出器，0.5.0 条目未记——违反宪法 §二「发版前核 CHANGELOG 与版本号一致」。CHANGELOG 0.5.0 属前任务未提交文件，但**本次变更合入时 CHANGELOG 必须同步**，否则发版即违规。

**建议**：提交本次变更时在 0.5.0（或新版本节）补条目：FileLogOutput 实装 + web 平台面影响。

## 二、范围外发现（log-viewer 任务遗留文件，仅报告）

### #5 🟡 面板每 200ms 全量重读重排序 —— view/log_viewer_data.dart:25

每次节流刷新/筛选变更都 `getAllLogs()` 全量读盘、逐行 JSON 解析、UI 线程重排序；多 MB 存储下重复 jank/OOM 压力。已流式的 ViewerBridgeOutput 条目可增量追加。

### #7 🟢 悬浮球拖拽缺 onPanCancel —— view/log_viewer.dart:340

系统手势（来电/切后台/返回滑动）打断拖拽时 `_dragging` 卡 true，贴边动画永久失效（球瞬移）。

### #8 🟢 _routeLabel 对 null route 渲染 'Null' —— route_log_observer.dart:79

`didReplace` 签名参数可空，null 时 `runtimeType.toString()` 输出字符串 'Null' 进日志流（如 `replace: Null -> /home`）。

## 三、裁决区（需求方逐条裁决后回填 ledger）

| # | 建议 | 待裁决 |
|---|---|---|
| #1 debugPrint 回环 | 必修（developer.log 替换 4 处） | 修 / 不修 |
| #2 坏 sink 不复位 | 修（flush/close 抛错置空自愈） | 修 / 不修 |
| #10 CHANGELOG 缺条目 | 提交时补 | 本次补 / 发版前补 |
| #3/#4/#6/#9 | 维持报备（参照同款 quirk / 已裁定） | 维持 / 升级为修 |
| #5/#7/#8（范围外） | 仅报告，归 log-viewer 遗留面 | 记录 / 另开任务 |
