# 调研：material.dart deprecation 与 material_ui 迁移（2026-11-27）

> 触发：cutils 0.6.2 pub.dev 评分 static analysis 段 30/50，10 条 issue 中 9 条 INFO
> 为 `package:flutter/material.dart` deprecated（pub.dev 分析 SDK ≥3.47）。本报告只
> 调研不动码；结论供裁决。

## 一、官方事实（来源见文末）

- Flutter 3.44 起 SDK 内 Material/Cupertino **代码冻结**；3.47（2026-08-12 发布）
  同步在 pub.dev 上线官方独立包 **`material_ui` 1.0 / `cupertino_ui` 1.0**
  （发布者 flutter.dev，内容 = 冻结的框架代码原样）。
- **3.50 起 `package:flutter/material.dart` 正式标 deprecated**（本仓 pub.dev 评分
  见到的 INFO 即此）；**未公布移除日期**——deprecated ≠ 不可用，现有代码在 3.50+
  仍编译运行。
- 官方自动迁移：`dart fix --apply --code=migrate_design_widgets`（改 import；**不**
  自动改 pubspec，需自行 `flutter pub add material_ui`；需跑两轮清尾）。
- 本地化变化：Material 本地化 delegates/文案移入 material_ui
  （`GlobalMaterialLocalizations.delegates` 聚合），`flutter_localizations` 混用会
  ambiguous_import；gen-l10n 在 3.50 尚有未闭环问题（issue 191072）。
- **对库类包的官方口径（原文）："Treat this migration as a major version bump
  for your package."**——迁移后符号虽同名，但类型来自全新库：`ColorScheme` /
  `TextTheme` / `FloatingActionButtonLocation` 等在 material.dart 与 material_ui
  之间**静态类型互不相容**，依赖带此类签名的库迁移 = 强制下游一起升。
- 官方提供了 `MaterialUiCompatibilityBridge`（给 App 等未迁依赖的过渡桥），但它
  **救不了 API 签名耦合**，且本身也是 deprecated-by-design。

## 二、cutils 现状盘点（本机 grep 实证，9 个 import material 的文件）

| 文件 | 实际用量 | 分类 |
|---|---|---|
| `lib/ui/calculate_utils.dart` | TextPainter / TextStyle / BuildContext | **可无损降级**（painting + widgets 层即够）|
| `lib/system/keyboard_util.dart` | KeyEvent / LogicalKeyboardKey / SystemChrome / BuildContext | **可无损降级**（全是 services 层）|
| `lib/log_collector/view/log_viewer_theme.dart` | 纯 `Color` 常量 | **可无损降级**（painting 层）|
| `lib/ui/image_utils.dart` | Image / Widget 为主，仅 `Icons.broken` ×1 属 material | **主体可降**；该图标需替代方案（自绘/文字符号）或残留 material |
| `lib/ext/widget_ext.dart` | `Material` ×3、`InkWell` ×3、Colors.transparent | 真用 Material（InkWell 涟漪组件）|
| `lib/system/system_utils.dart` | SnackBar ×13、Scaffold ×2、Text | 真用 Material |
| `lib/log_collector/view/log_viewer.dart` | MaterialApp / Colors / Icons / Icon | 真用 Material |
| `lib/log_collector/view/log_viewer_panel.dart` | Scaffold / SnackBar / Chip / TextButton / TextStyle | 真用 Material |
| `lib/log_collector/view/log_viewer_entry_tile.dart` | Text / TextStyle / InkWell / Chip / Material | 真用 Material |

- 无损降级 3 文件（painting/widgets/services 均 SDK 内置，下游零感知）→ INFO 9 条
  降到 6 条，**零破坏、零 SDK 下限变化**。
- image_utils 若接受替代图标方案 → 再降 1 条（有轻微视觉变化：错误占位图图形变）。
- 真用 Material 的 5 文件：其中 4 个属于**可选的日志查看器 UI**（默认关闭、
  attachViewer 显式启用），1 个是 system_utils 的SnackBar 工具。

## 三、路线对比

| 路线 | 内容 | 收益 | 代价 / 风险 |
|---|---|---|---|
| A. 无损降级 | 上表 3（或 4）个文件换 painting/widgets/services import | INFO 9→6（或 5），**pub 分 +0**——pana 静态分析打分是档位制（static_analysis.dart:44-55）：40 分档只要求 0 warning，50 分档要求 lint 清零；残留 6 条 INFO 仍卡在 40 分档 | 零破坏；1 行级改动 ×3；纯卫生收益，无分数收益 |
| B. 全迁 material_ui | 5 个真用文件迁移 + pubspec 加依赖；官方 dart fix 可代劳 import | INFO 清零（+该段满分方向） | **major bump**（官方口径）；SDK 下限 3.3→3.47+（甩掉旧用户）；类型不相容强制下游同迁；本机无 3.47+ SDK，无法本地闭环验证 |
| C. 不动 | 维持现状 | 0 | 9 条 INFO 持续扣分（advisory 性质，无功能损失）|

## 四、结论与建议

1. **A 降级为「顺手卫生项」**（2026-11-27 修正：原判「pub 分小涨」经 pana 打分
   公式核实为错——档位制下残留 INFO 使 50 分档不可达，A 的分数收益为 0）。
   是否顺手做（3 文件 × 1 行 import）由需求方定，不值得为分数单独发版。
2. **B 观望，绑定两个信号**再动：① pub.dev 分析口径已把 material.dart 当 deprecated
   的今天，等 3.50 在下游普及率过半（现在迁 = 强拖全部下游升级）；② 与 cutils
   1.0（或 0.7 major）规划合并做——官方本就定性 major bump，单独为一个 advisory
   INFO 发 major 不值。
3. 日志查看器本就是「默认关闭的可选 UI」，其 material 耦合面收敛在 view/ 目录内，
   未来迁移成本有界。

## 五、环境缺口

本机最高 Flutter 3.38.10，**无法本地复现该 INFO**（deprecation 自 3.47/3.50 起）；
若要求本地闭环验证 A/B 的效果，需安装 3.47+ SDK——属环境变更，另行确认。

## 来源

- 官方迁移指南：<https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui>
- What's new in Flutter 3.47（3.47 发布与包上线时间）
- 生态观察：<https://akhilgite.medium.com/flutter-just-moved-material-out-of-the-core-sdk-you-have-until-november-0c0b69a3421a>
- pub.dev cutils 0.6.2 score（10 issue 构成）
