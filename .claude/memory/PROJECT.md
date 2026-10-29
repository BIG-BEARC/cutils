# 项目事实锚点（PROJECT）

> 丁-Copy 项目锚点层（指针 ④ 行启动载入）：宪法（`.claude/crules/constitution.md` 共享副本）只装通用纪律、保持 pristine 可哈希对拍，**项目特有事实全部落本文件**——冲突时项目事实胜（优先级：项目事实 > 通用纪律）。本文件为模板，init 引导填写后即项目制度资产（永不覆盖语义同 memory 族）。
>
> 来源：2026-10-27 由丁-tracked 老形态（根 CLAUDE.md v1.1.3 合并体）原子迁移——§七 / §十二 / 档位为既有已填项，§十三~§十六 为项目特有章节原文迁移。

## §七 技术栈（init 三选一后填）

- 本项目最终类型：**类型 B：工具库风格（纯 Dart 工具模块）**——`cutils` 是纯 Dart 工具集合（num/ext/datetime/regex/json/crypto/file/storage/net/system/ui/event/identifier/log/log_collector…），**无平台通道**（plugin 脚手架已移除，`pubspec.yaml` 不声明 `flutter.plugin.platforms`）。`lib/<domain>/<module>.dart` 自包含模块被下游按全路径直接 import；顶层 `lib/cutils.dart` 是 barrel 统一 re-export。`example/` 仅做调用演示。无原生侧——宪法 §八/§十中「平台通道 / 原生对齐 / 联邦接口」纪律不适用。
- 字体策略：不适用（工具库无 UI 适配语境；example 仅演示插件表面）。
- 定位演进（2026-10-27 r2-#20，随 0.5.0 落地）：cutils = 纯工具库 + 可选日志查看器 UI（默认关闭、显式 `attachViewer` 启用，`log_collector/view/`）——设计裁决见 [decisions/2026-10-27-log-viewer.md](decisions/2026-10-27-log-viewer.md)。

## §十二 项目附录（init 填）

- 项目名称：`cutils`（Flutter 公共工具库，普通包非 plugin；消费方按 `package:cutils/<domain>/<module>.dart` 或顶层 barrel 引用）
- 构建 / 分析 / 测试命令：`flutter pub get` · `dart analyze`（零 warning 硬门）· `flutter test` · 单文件 `flutter test test/<dir>/<file>_test.dart` · example 验证 `cd example && flutter run`
- 协作偏好（可选——固定语言 / 提交触发词覆写 / 提速档声明）：固定中文回复；提交触发词 `commit` / `push` / `提交`（人工提交，禁自动）
- 分档执行（2026-10-28 方案 v3 裁，详 docs/方案-2026-10-28-SDD耗时与优化.md；默认倾向，
  新建逐批仍圈三要素＋Gate 例外台账，AI 不得自行升档）：
  - 小（顺手小加：纯 additive、≤3 文件、不动既有公开签名）／
    复写重构（有样可照：既有模块内新增、从外部吸收复写、不动公开签名的模块内重构——动签名的归大）
    → superpowers:executing-plans inline＋内置批末终审（终审席显式指定最强模型档）；
    直改 main、实施者不 commit、评审包=工作区 diff、收尾提示需求方提交
  - 新建（从零起稿：新模块单域 5-10 文件，接口结构现定）→ SDD 提速档：逐批圈三要素（范围/规模/验证档）；预期 2-2.5h 系推算，试点后回填
  - 大（动公开面：改既有公开签名/破坏面/新子系统/跨域）→ 全 SDD
  - 恒定：独立终审 1 席（知悉：glm 网关 opus 实映 flash）；公开 API 任务独立复跑；双 Gate；大档每任务 fresh implementer
  - 指定权：「<需求> 走小/复写重构/新建/大 档」（急说「复写档」，台账记全名）、「档位：X」「改走 X」即指定，
    AI 回显「指定 X（判据默认 Y）」并记计划头；只说「中」AI 反问「有现成的可复写，还是从零新建？」；
    改档同腿形自下一任务生效、跨腿形限实现开始前；无指定时 AI kickoff 先报默认档再进场；
    指定更快档不豁免恒定项，豁免须逐次显式＋Gate 例外台账；AI 不自行偏离默认档（更快/更全皆禁）
  - 本表为宪法 §三意义上的需求方明示偏好，覆盖 skill 默认（含 executing-plans 的 worktree/逐任务提交预设）
- 大需求触发的本项目映射（可选）：
- 兼容面说明：0.1.0 为破坏性重构（详见 CHANGELOG）；定位为公共 util，无存量下游迁移包袱
- 档位：标准〔normal〕【已选】

## 支持矩阵

见 `.claude/memory/platform-pitfalls.md` 头部（init 三段式生成：机械读初稿 → 人核对 → 人补；本仓 1.1.3 init 已落，坑卡两则在册）。

---

> 以下为项目特有章节，自根 CLAUDE.md（丁-tracked v1.1.3 合并体）原文迁移，编号沿用。

## 十三、cutils 架构与模块地图【项目特有】

`cutils` 是**纯工具库**。`lib/` 下按领域分目录，每个目录一组工具；顶层 `lib/cutils.dart` 是 **barrel**，统一 re-export 全部核心模块——消费方可 `import 'package:cutils/cutils.dart';` 一行导入，也可按全路径 `import 'package:cutils/num/money_utils.dart';` 按需导入单个模块。

因为下游直接按路径 import 每个 util，所以**每个 util 的公开 API 实际上都是对外发布的接口**——保持签名稳定，避免破坏性的重命名（详见宪法 §十）。

> 历史：本包原是 `flutter create --template=plugin` 生成的 plugin（`Cutils`/method_channel/android/ios，仅 `getPlatformVersion()`），已在 0.1.0 重组中移除。

模块地图（按领域划分）：

- `num/` —— 金额 / 高精度计算（`money_utils`、`money_unit`、`num_utils`），基于 `decimal`。
- `ext/` —— 内置类型扩展（`string_ext`、`int_ext`、`double_ext`、`bool_ext`、`object_ext`、`widget_ext`），`ext_fun.dart` 是 barrel。
- `datetime/` —— 日期时间（`date_utils` 的 **`DateTimeUtils`**、`timeline_util`、`timer_util` 及 zh/en 本地化信息）。⚠️ 类名是 `DateTimeUtils`，已避开 Flutter SDK 的 `DateUtils` 同名。
- `regex/`、`json/` —— 正则 / JSON。
- `crypto/` —— 加解密（**`CryptoUtils`**，用 `crypto` 包；md5/sha256/hmac-sha1/hmac-sha256/base64/xor）。
- `file/`、`storage/`（SharedPreferences 的 `SpUtils`）、`net/`（connectivity）。
- `system/` —— 设备 / 包信息、键盘、系统工具。
- `ui/` —— Flutter 框架 UI 工具（`calculate_utils` 文本测量、`image_utils`）。
- `event/`（事件总线）、`identifier/`（`random_utils`、`uuid_utils`）。
- `log/`（`logger` 包薄封装）vs `log_collector/`（完整日志收集子系统，见下）。
- 顶层 barrel `lib/cutils.dart`。

> 0.1.0 重组变更：合并 `date/`+`time/`→`datetime/`；`encrypt/`→`crypto/`；`sp/`→`storage/`；解散 `utils/` grab-bag → `event/`+`ui/`+`identifier/`；`text/` 拆入 `ui/`+`ext/`；移除 plugin 脚手架与 `scanner/`、`serial_util`（硬件延期到独立子包 `cutils_pos`）。

## 十四、`log_collector/` 子系统【项目特有】

最复杂的模块——完整说明见 `lib/log_collector/README.md`。数据流：

`LogInterceptor`（来源：debugPrint / 异常 / 文件）→ `LogCollector` 单例（入队后按 level + tag 过滤）→ `LogStorage`（内存 + 文件）**以及** `LogOutput`（控制台 / 文件 / 网络 / 批量）。

- 入口是顶层单例 `logCollector`（= `LogCollector.instance`）；`LogCollectorHelper` 提供 `quickInitialize()` 以及按级别的辅助方法。
- `initialize()` 幂等（由 `_isInitialized` 守卫）；`dispose()` 在销毁前会先排空队列。
- 整个模块通过 `log_collector_export.dart` 统一导出；import 路径为 `package:cutils/log_collector/...`（已统一修正，原为从宿主 App 抽出时遗留的宿主包路径）。

## 十五、常用命令【项目特有】

```bash
flutter pub get                       # 拉取依赖（本包使用了平台插件）
dart analyze                          # 静态分析（零 warning 硬门）
dart fix --apply                      # 自动修复机械性的 lint / 分析问题
dart format                           # 每次改动后格式化

flutter analyze                       # 代码检查
flutter test                          # 跑全部测试（package:test + mocktail）
flutter test test/file/file_utils_test.dart        # 只跑单个文件
flutter test --plain-name "barrel 导出关键公开符号"  # 按名字跑单个测试

cd example && flutter run             # 通过 demo app 验证插件接口
```

最近的几次提交专门在清理分析器告警（"消除错误警告"）。每次结束工作前都应跑一遍 `dart analyze`，任何告警都视作回归。

## 十六、本仓库特有的约定【项目特有】

- **import 分组头注释** —— 现有文件以 `// Dart imports:`、`// Flutter imports:` 分块开头。新增文件时沿用该顺序。
- **作者文档块** —— 较大的模块带有 `/// * @Author: chuxiong ...` 头部。新增模块时遵循该写法。
- **业务逻辑注释用中文** —— 同一文件内保持一致，不要中英混用。
- **测试**使用 `package:test` / `flutter_test` 配合 `mocktail`；平台依赖（如 path_provider）通过 `MockPathProviderPlatform` 打桩（见 `test/file/file_utils_test.dart`）；barrel 解析见 `test/cutils_barrel_test.dart`。
- 通用 Flutter/Dart 代码风格、主题与 UX 指南另见 `docs/FLUTTER_GUIDELINES.md`（若存在）。
