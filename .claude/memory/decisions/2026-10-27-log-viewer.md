# 2026-10-27 日志查看器（悬浮球 + 面板）方案定稿

## 背景

cutils 需要 App 内随时唤出的日志查看能力（悬浮球 + 全屏面板），对标 talker 的视觉形态。经 brainstorming 需求收集（悬浮球统一四平台 Android/iOS/Windows/macOS、配置开关默认关、网络=dio 但可能换、路由同理）与三轮评审闭环后定稿。方案文档：`docs/superpowers/specs/2026-10-27-log-viewer-design.md`；评审全文：`docs/评审-plan-log-viewer.md`。

## 决策记录

1. **路线：方案 A 自建查看器**，数据取自现有 log_collector 管线——否决引入 talker_flutter（双日志系统/history 撕裂/下游被动背依赖）、本仓数据喂 talker UI（接缝维护成本）、ume（debug 定位、桌面不可用）。
2. **「抄视觉不抄码」**：talker 的级别配色与结构化展示作为视觉规格参照（不引依赖、不拷代码，规避 MIT 归置问题）。
3. **数据源 D7：`getAllLogs` 全语义（内存+文件，含重启前历史）+ 装配层合并去重**（r2-#1 需求方裁决）：稳定键 timestamp+level+tag+message+source；不动存储查询 API。原「文件条目只补内存覆盖不到区间」优化在评审 r3-#1 核实无实现路径（`getLogs` 不携带条目来源）后撤回——**教训：修订表述先过「可实现性」再落盘**。
4. **网络打点 D4：`LogCollectorHelper.network()` 统一入口**（适配器模式）——dio 只进 example（`network_log_dio_adapter.dart`，已授权新增依赖），cutils 核心零新依赖；statusCode 推导级别（null/5xx→error、4xx→warning、2xx/3xx→info、显式 level 覆盖），extra 恒六键。
5. **路由打点 D5：原生 `NavigatorObserver`（RouteLogObserver）**，不绑 go_router/auto_route——对二者仅「机制兼容预期，未实测」（r2-#2 降级表述）。go_router 用户可经其 `observers:` 接入。
6. **桥接 D6：`ViewerBridgeOutput`（`addOutput` 插件点）**，`isConsole=false` 故 suppressConsole 条目仍入面板；悬浮球 Overlay 挂载（D8）+ 路由名 `cutils_log_viewer` 自指忽略。
7. **面板只读**：无「清空」按钮（`clearLogs()` 内存+磁盘一起删，数据破坏面，builder check #6 揪出）；导出走现成 `exportLogs()`。
8. **过滤归属（r3-#2 钉死）**：时间窗（默认最近 1 小时）/级别阈值（≥）在**装配层**；关键词搜索在**面板本地**。
9. **定位演进**：cutils 从「纯工具库」演进为「含可选日志查看器 UI」（r2-#20），落地时同步更新 NAVIGATION/PROJECT §七 定位描述。

## 实施约束

- 收尾档=重型（公开 API 变化）；`dart analyze` 零 warning + `flutter test` 全绿；CHANGELOG 按顶层 barrel 口径（`lib/cutils.dart:47` 已 re-export log_collector_export）记导出面扩大，升 0.5.0。
- 三阶段：数据源（LogSource.route + network() + RouteLogObserver）→ 查看器 MVP（桥接+球+面板）→ 完善+example dio 适配器。
- 范围外记录项（只报告不修）：log_collector README.md:26 架构图含不存在的 `FileLogInterceptor`。
