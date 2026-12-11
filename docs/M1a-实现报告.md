# M1a 实现报告（纸间 · PaperSpace）

> 范围：按 design/handoff 的 14 条上线路由 + 本轮新增 `/import`，交付可运行的 M1a 实现。
> 验收口径（用户确认）：`flutter analyze` 零 issue + `flutter test` 全绿；**不启动模拟器**。

## 1. 已确认的 18 项口径

| # | 决策 | 结果 |
|---|---|---|
| 1 | 范围 | handoff 全量 M1a（14 条路由）+ 导入 |
| 2 | 数据层 | 主文档 §5 完整 schema；卡型 V1 只启用 basic |
| 3 | 状态/路由 | Riverpod 3 + go_router |
| 4 | 落盘 | `<本机路径已脱敏>` |
| 5 | 包名 | `io.github.morangsu.paperspace`（Dart 包 `paper_space`，显示名「纸间」） |
| 6 | 验收 | `flutter analyze` + `flutter test`，不实跑 |
| 7 | 视觉 | v1 原型实际 CSS 令牌 |
| 8 | 备份 | 只做导出（JSON），恢复占位 |
| 9 | 延后 | /ai /sync /stats /tags /onboarding /error /history 不做 |
| 10 | 导入入口 | 新增 `/import`（第 15 条） |
| 11 | 卡型映射 | 只收两字段正反面；多字段/填空/媒体跳过并报告 |
| 12 | apkg 覆盖 | schema 11 + 18，容器 anki2/21/21b |
| 13 | 依赖 | 按清单全量接受 |
| 14 | 种子 | debug 注入、release 空库、可清除 |
| 15 | 设置存储 | 新增 Drift 表 `app_settings` |
| 16 | 文档 | README + 本报告 + 设计文档附录 A + 本地 git init |
| 17 | 文案 | `AppStrings` 常量，Material 中文靠 localizations |
| 18 | 图标 | 珊瑚橙 + heroicons 书页 glyph（vector 自适应图标） |

## 2. 依赖清单

运行时：`flutter_riverpod` 3.5.0、`go_router` 18.2.0、`drift` 2.36.0、`sqlite3_flutter_libs`、
`sqlite3` 3.9.3、`path_provider`、`path`、`intl`、`flutter_localizations`、`fsrs` 2.0.1、
`archive` 4.7.1、`zstd_neo` 3.0.0、`csv` 8.0.2、`html` 0.15.8、`crypto` 3.0.8、`file_picker` 13.6.1、
`share_plus` 13.3.1、`uuid` 4.7.0、`unorm_dart` 0.3.4、`material_ui`（SDK 模板自带）。

开发：`build_runner`、`drift_dev` 2.36.0、`flutter_lints` 6。

**相对批准清单的增量：`unorm_dart`**。原因：§6.3 去重管线要求 Unicode NFC，Dart 核心库不提供归一化；
这是纯 Dart 实现（Unicode 18.0，unorm 的移植），不引入 FFI。

**框架迁移**：Flutter 3.50.3 把 `package:flutter/material.dart` 标记为弃用，建议改用
`package:material_ui/material_ui.dart`。为达成「零 issue」，全部界面文件已迁移到 `material_ui`
（`GlobalMaterialLocalizations.delegates` 一并从该包取），API 行为一致。

## 3. 关键实现点

- **FSRS 封装**：`FsrsV6Engine` 固定 `enableFuzzing: false`；同日 Hard 补 `S=max(S_new,S_prev)`；
  `intervalFor` 按库内私有公式 `round((S/FACTOR)·(r^(1/DECAY)−1))` 重写并 clamp 到 1–36500 天。
- **`decay` 语义澄清**：公式常量是 `-w20 = -0.2`（`1/|decay| = 5` 才是「5」的来源）。设计文档 §6.2.2
  注释写作 `1/parameters[20]=5`，实现取 `-0.2` 并在代码注释与本报告标注，未改文档正文。
- **取卡**：`R = reviewPerDay − reviewCount − reservedReview`，`C = min(sessionCap, R)`；先到期旧卡
  （`state IN (1,2,3)`）再新卡；预留与租约同事务写入；评分时 `review_count+1 / reserved_review−1`，
  新卡首评再 `new_count+1 / reserved_new−1`。
- **归还幂等**：`UPDATE review_sessions ... WHERE status=0` 检查影响行数，先抢状态锁再改计数器。
- **超时扫描**：App 进入复习页前调用 `expireStaleSessions`；租约 5 分钟、心跳 30 秒。
- **导入**：解析在 `Isolate.run`，写库在主 isolate 分批事务（每批 200 条）；zip 条目 >50MB、解压总量
  >200MB、含 `..` 路径一律拒绝。
- **HTML 处理**：导入与展示前统一 `stripHtml`（剥离 script/style/iframe/object/embed + 实体解码），
  V1 卡片只存纯文本。

## 4. 验证结果（本机实跑）

| 项 | 命令 | 结果 |
|---|---|---|
| 静态分析 | `flutter analyze` | **No issues found**（10.7s） |
| 单元/组件测试 | `flutter test` | **58 passed** |
| 数据库代码生成 | `dart run build_runner build` | 成功（19 outputs） |

测试分布：

- `fsrs6_engine_test.dart`（9）：fixture 重放（28 场景逐位比对 S/D/interval/state/step，容差 1e-9）、
  New 四档 initial、Review 四档 S/D/间隔（2.1640/7.2961+10m、15.0064/6.1394+15d、32.8496/4.9826+33d、
  78.5580/3.8259+79d）、同日 Hard 钳制、跨天不钳制、`intervalFor` 上下限、四档预览。
- `queue_test.dart`（7）：取卡决策表逐行。
- `review_transaction_test.dart`（8）：预留、评分转账、正常结束归还、重复结束幂等、租约超时扫描、
  结束后评分被拒、总闸耗尽、软删后仍保留日志。
- `import_service_test.dart`（5）+ `csv_import_test.dart`（8）+ `apkg_import_test.dart`（7）：
  去重、事务写入、RFC 4180、BOM、制表符、schema 11/18、anki21b(zstd)、路径穿越、非 zip 拒绝。
- `deck_config_test.dart`（7）：默认值、合法值、越界回退、版本拒绝、坏 JSON、往返。
- `dedupe_test.dart`（7）：HTML/实体、NFC、空白与大小写折叠、SHA-256 形状、媒体识别。
- `app_smoke_test.dart`（1）：空库启动落在复习页空态。

## 5. 未验证（必须如实列出）

1. AVD/真机实跑、截图对照、手势/安全区/字体度量/predictive back —— 本轮不做。
2. `flutter build apk` —— 未执行，Kotlin/Gradle/资源链路未实测。
3. §7 真机性能基线（评分事务 P95、reviewCard 单次耗时）—— 未产出；只有此前 JIT 引擎基准
   （均值 0.10–0.21µs、P95 148ns）。
4. API 24–25 启动图标 PNG 回退—— 仍是模板默认图，未栅格化。
5. 导入的 zip 炸弹「总量上限」路径未被单测触发（构造 50MB 条目成本过高），仅代码存在。

## 6. 留给 M1b / 后续

- 恢复（导入备份 JSON）、计数器合并（§10.2）、备份清单校验。
- 卡片浏览增强（标签过滤、软删回收站 UI、bulk 操作）、`/stats`、`/card/:id/history`。
- cloze / choice 卡型的解析与渲染（表结构已留位）。
- 真机基准报告与视觉验收（含 DPR、动态字体、TalkBack）。
