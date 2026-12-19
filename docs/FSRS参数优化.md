# FSRS 参数：自定义权重与实验性优化器（v3.23 pending）

> 日期：2026-12-19；分支 `pending`（未升版本、未发布）。对应调研与可行性结论见 [FSRS 参数优化 spike 报告](FSRS参数优化-spike报告.md)。
> 本轮保留 `fsrs` 2.0.1 作为实际调度器；`fsrs_dart` 0.3.0（官方 `fsrs-rs` 7.0.0 FFI）**只用于参数优化与评估**。

## 1 自定义 FSRS 权重（学习参数页 → FSRS 参数（高级））

- 入口：科目 → FSRS 参数 → 学习参数页底部「FSRS 参数（高级）」卡片。
- 状态：`当前：默认 FSRS-6 权重` 或 `当前：自定义 FSRS-6 权重（21 个）`。
- 操作：
  - **导入权重**：粘贴 JSON 数组，或逗号/空格/分号/换行分隔的 21 个数字；越界/数量不符/非数字会留在对话框内报错，不写入。
  - **复制当前权重**：复制当前生效的 21 个权重（默认或自定义），逗号分隔，可直接粘贴到外部 FSRS 工具或本页导入框。
  - **恢复默认**：清除本牌组自定义权重（需点「保存」生效）。
  - **评估并优化参数（实验）**：进入优化器页（见 §2）。
- 校验：必须恰好 21 个有限数字，且落在当前 `fsrs` 2.0.1 的 `lowerBoundsParameters` / `upperBoundsParameters` 内；保证 `Scheduler` 接受。
- 持久化：`DeckConfig.fsrsParameters` ⇄ `config_json.fsrs_parameters`（可选字段）；`DeckConfig.currentSchemaVersion = 3`。
  - 旧 `schema_version` 1/2 配置无需迁移即可读取；缺省该字段 = 默认权重。
  - 修改任一配置后保存会写入 schema 3；旧版 App 读到 schema 3 会在配置解析时提示并回退默认（不要指望旧版 App 能继续使用自定义权重）。
  - 备份/恢复/主库同步里的 `config_json` 原样携带该字段（与其它牌组设置同路径）；刷题同步不受影响。
- 生效范围：仅影响该牌组的 `FsrsV6Engine`（`initial`、`review`、`decay`、`intervalFor`）；父科目配置用于父科目发起的复习（含子科目卡，沿用现有取卡范围规则），子科目自己的配置只影响子科目。
- 默认值保持不变：仍使用 `fsrs 2.0.1` 的 `defaultParameters`（与 fsrs-rs 的 FSRS-6 默认权重不同，详见 spike 报告）；本轮不做默认值迁移。
- 权重工具：`lib/features/review/fsrs_parameters.dart`（解析/校验/导出/生效参数）。
- 回退：应用优化器参数后未离开学习参数页时，可点「撤销上次应用」恢复应用前配置并立即保存；离开后可用「恢复默认」或重新导入/复制原权重（应用前建议先「复制当前权重」留底）。

## 2 实验性参数优化器

### 2.1 入口与界面

- 路由：`/deck/:id/fsrs`（学习参数页「评估并优化参数（实验）」推入，携带当前页面上的配置；也支持直接访问读取已保存配置）。
- 页面 `FsrsOptimizerPage`：
  - 显示牌组名、当前参数来源、有效日志条数、涉及卡片数、训练样本（item）数；
  - 显示门槛与状态（样本不足 / 训练后未达改善门槛 / 达到门槛）；
  - 显示同一训练样本上的当前/训练后 log loss 与 RMSE bins、训练耗时；
  - 展示训练出的 21 个参数；
  - 展示间隔预览（一张已复习卡片：S=7 天、D=5、按时复习，四档评分下当前 vs 训练后的下一间隔）；
  - 仅当状态为「达到门槛」时「应用训练参数」按钮可用；点击后弹确认框，确认才写入。
- 写入：确认后调用 `DecksController.updateConfig` 保存本牌组配置（使用传入的完整配置 + 训练参数），页面返回更新后的 `DeckConfig` 给学习参数页；学习参数页刷新状态并显示「撤销上次应用」。

### 2.2 数据范围与日志映射

实现：`lib/features/review/fsrs_optimizer.dart`（`FsrsOptimizerService`）。

- 范围：当前牌组 + 子科目（`DeckTree.subtreeIds`）；`cards.deleted_at IS NULL`；`review_logs.card_id IS NOT NULL`（跳过孤儿日志）。
- SQL 排序：`card_id, reviewed_at, id`，按卡片分组。
- 映射为 `FsrsReviewLog`：
  - `grade` 1–4 → `FsrsRating`；
  - `state_before` 0 → 新卡（`phaseBefore = null`，开启新历史）；1/2/3 → learning/review/relearning；
  - `elapsed` = 相邻两次 `reviewed_at` 的真实时间差（Duration），**不使用 `elapsed_ms`（作答耗时）**，也不使用按本地日历日舍入的 `elapsed_days`；首条为 0；
  - `memoryBefore` 用上一行的 `stability_after`/`difficulty_after` 兜底（`itemsFromLogs` 只用 rating/phase/elapsed，不读取 memory）；
  - `numRelearningSteps = config.relearnStepsMin.length`；`enableShortTerm = true`（默认）；FSRS 版本固定 v6。
- 训练在 `fsrs_dart` 内部 isolate 运行，不阻塞 UI；只读数据库，不写牌组配置。

### 2.3 门槛与应用条件

- 训练样本门槛：`fsrsOptimizerMinimumItems = 300`（spike 观察：80–150 个 item 抛 NotEnoughData，300 起可训练；按保守起点设定）。不足时直接返回「样本不足」，不调用优化器。
- 异常：`FsrsNotEnoughDataException` 转为「数据仍不足」状态；其它错误由页面显示错误与重试按钮。
- 应用门槛：训练后 log loss 需比当前参数至少降低 `fsrsOptimizerMinimumLogLossImprovement = 0.001`，且训练参数通过 `validateFsrsParameters`（21 个、有限、在旧调度器边界内）。未达门槛时只展示评估/预览，**应用按钮不可用**。
- 评估口径：当前/训练模型都在同一训练样本上计算 log loss/RMSE（非独立留出集）；该指标仅作门控与参考，不能证明线上记忆效果提升；真实数据不足或未改善时保持原参数。
- 训练前后日志/参数不落盘；应用成功才写入 `decks.config_json`。

### 2.4 依赖、构建与许可

- 新增 `fsrs_dart: 0.3.0`（MIT wrapper）及其传递依赖 `native_toolchain_rust`、`toml`；原生库来自 `fsrs-rs 7.0.0`（BSD-3-Clause）。
- 构建 hook 从 `github.com/iv-re/fsrs-dart` 的 GitHub Release 下载预编译库并按包内 SHA-256 校验（Windows x64 / Android arm64 等）；下载失败时回退到本地 Rust 编译（需要 cargo/NDK）。本机已缓存并在 Windows 主机与 vivo arm64 真机验证原生库可运行。
- APK：带该依赖后本地 release 包从 83.0MB 变为约 83.6MB（增加 `lib/arm64-v8a/libfsrs_dart.so` 539,744 字节）；仅打包 arm64-v8a。
- 已在 `THIRD_PARTY_NOTICES.md` 登记 `fsrs_dart` 与 `fsrs-rs` 许可。

## 3 验证（2026-12-19，主机 + vivo 手机）

- `flutter analyze --no-pub`：No issues。
- `flutter test --no-pub`：**755 通过 / 4 跳过**（新增 14 条：
  - `test/fsrs_custom_weights_test.dart` 6 条：解析/校验、schema 3 往返/旧 schema 兼容、非法权重回退、引擎使用自定义 initial/decay、Drift 持久化与清除；
  - `test/fsrs_optimizer_service_test.dart` 2 条：范围/已删除卡/孤儿日志过滤与样本不足、足够样本端到端训练与评估；
  - `test/fsrs_optimizer_page_test.dart` 4 条：展示评估/预览与确认写入、未达门槛禁用、样本不足、失败重试；
  - `test/deck_settings_fsrs_test.dart` 2 条：导入校验/复制/保存/恢复默认的完整页面流程，以及从学习参数进入优化页→确认应用→返回→撤销的 GoRouter 流程）。
- 本地 `flutter build apk --release --no-pub` 通过：83.6MB（87,695,349 字节），正式 release 签名证书 SHA-256 仍为 `25b3dbfc…`，versionName/versionCode 仍为 `3.22.0+31`（pending 代码，不是对外发布包）。
- vivo V2148A 真机：覆盖安装本轮 pending release 包（同签名/同 versionCode，数据保留），启动进入总览正常、无崩溃；因手机当前无科目/无复习日志，未在手机 UI 上实际走通导入权重与优化器流程。设备上单独探针已验证 `fsrs_dart` arm64 release 运行（1800 item 训练 21ms）。
- 真机安装前已备份设备 `files/paper_space.sqlite`、WAL/SHM 与 shared_prefs 到本地 `build/backup_phone_fsrs_20261219/`；本次未修改手机业务数据。

## 4 未验证 / 边界

- **真实用户数据上的优化收益未验证**：本地测试快照只有约 96 条有效日志/40 个 item，低于门槛；合成数据留出集未改善。样本门槛（300）与改善门槛（0.001）是保守起点，后续可按真实数据调整。
- **设备 UI 未逐项真机走查**：导入/复制/恢复默认/优化器页布局与交互只在组件测试和 GoRouter 流程测试覆盖；未在手机/平板上手动操作；平板未连接。已做手机安装启动冒烟。
- **AOT/R8 release 运行时**：手机 release 包启动正常；未在 release 包上实际执行优化器训练（优化器 release 运行证据来自独立探针，非纸间正式包）。
- **供应链**：`fsrs_dart` 仓库年轻（0.3.0）；构建期依赖 GitHub Release 预编译库可用，离线/下载失败时需 cargo 回退。CI run `50425872200` 已在 Ubuntu 上成功下载预编译库并跑通优化器测试；若需更强可复现性，应固定/内置预编译库或自建源码构建。
- 语义差异：现有 `fsrs` 2.0.1 默认权重与 `fsrs-rs` FSRS-6 默认权重不同；优化器训练参数后由现有 Dart 调度器执行，长序列与 fsrs-rs 评估可能存在约 0.1%–1% 的间隔差异（同一参数下两者早期 S/D/due 一致），因此同步/多端观察到的间隔可能随设备端训练参数不同而略有差异。
- 撤销仅限停留在学习参数页时的「撤销上次应用」（内存中的上一次配置）；离开页面后不保留跨重启撤销栈，可用恢复默认或手动重新导入。
- 自定义权重写入 `decks.config_json` 后遵循现有牌组配置的同步/备份路径；旧版 App 无法正确解析 schema 3 会回退默认。本轮未升版本、未合并 `main`、未发布。
