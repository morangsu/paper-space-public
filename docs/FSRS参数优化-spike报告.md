# FSRS 参数优化 spike 报告

> 日期：2026-12-19；分支：`spike/fsrs-optimizer`（本地实验，未推送）；基线：`pending` `f683e50`（`3.22.0+31` 未发布）。
> 结论先行：**`fsrs_dart` 的 FSRS-6 优化器在主机与 Android arm64 release 上可运行，性能足够；但当前真实样本数据太少，且合成数据上训练后 log loss 未降反升，不能自动套用，也不建议直接替换现有调度器。** 建议下一步做「受控的实验性入口 + 权重导入/导出与评估门控」，或先只做不依赖新包的权重导入/导出。
> 后续（2026-12-19）：按本文建议的路线 1+2 已落地，见 [FSRS 参数优化](FSRS参数优化.md)。

## 1 验证范围

- 依赖：`fsrs_dart 0.3.0`（MIT；依赖 `native_toolchain_rust 1.1.2`、`toml 0.18.0`），其原生库是官方 `fsrs-rs 7.0.0` 的 FFI 封装，默认模型 FSRS-7，可显式选 FSRS-6（21 参数）。
- 环境：Flutter 3.50.3 / Dart 3.14.3；Windows x64 主机；vivo V2148A（Android 13 / arm64）真机；独立探针包 `io.github.morangsu.fsrs_spike_probe`（验证后已卸载；未改动已安装的 `io.github.morangsu.paperspace`）。
- 真实样本：只读打开 `build/devcheck/dH.sqlite`（测试快照）：`review_logs` 96 条有 `card_id` 的有效日志 / 55 张卡 / 生成 40 个训练 item；未读取手机当前用户库。
- 合成样本：
  - spike2：200 张卡 × 10 次复习 = 2000 条日志 / 1800 个 item（按默认 FSRS-6 记忆模型模拟作答）；
  - spike3：1000 张卡 × 12 次 = 12000 条日志，按卡划分 800/200（9600/2400 条，8800/2200 item）训练/留出。
- 验证命令与原始结果保存在本地 `build/fsrs_spike/`（已被 gitignore）：`result_host.json`、`result_spike2.json`、`result_spike3.json`、`run_host.log`、`run_spike2.log`、`probe_app/`、`build_release_with_fsrs_dart.log`。

## 2 结果

### 2.1 构建、打包与运行

- 依赖增量：`pub add fsrs_dart:0.3.0` 仅新增 `fsrs_dart`、`native_toolchain_rust`、`toml` 3 个直接/传递依赖。
- 构建 hook 会从 `github.com/iv-re/fsrs-dart/releases/download/fsrs_<hash>/` 下载预编译库并用包内 `prebuilt_hashes.json` 做 SHA-256 校验；本次成功下载到 `.dart_tool/hooks_runner/shared/fsrs_dart/build/prebuilt_cache/f4ae3238.../` 下 Windows x64 与 Android arm/arm64/x64 库；失败时回退到本地 Rust 编译（本机 `cargo`/`rustc` 存在）。
- 带依赖的 paper_space release 构建通过：APK 从 83.0MB → **83.5MB**（+约 0.5MB）；仅打包 `lib/arm64-v8a/libfsrs_dart.so`（539,744 字节）。Dart 代码未引用该包时原生库也会被带入（hook 对所有依赖执行）。
- 本地已知坑：`GeneratedPluginRegistrant.java` 残留 `integration_test` 注册时需按交接文档处理；与 fsrs_dart 无关。
- 独立探针 App（release，arm64）在 vivo 真机运行成功：
  - 1800 个 item、200 张卡 / 2000 条日志：**train 21ms、整个探针 91ms**；
  - debug 包：train 57ms、整个探针 1062ms（JIT 下的参考值）。
  - 设备上 `first_good_s=2.3065`、`first_due_minutes=10`，与 FSRS-6 默认模型一致。

### 2.2 与现有 `fsrs` 2.0.1 调度器的关系

- **同一组参数下两条实现基本一致**：把 `fsrs.defaultParameters` 传给 `FsrsModel(parameters: ...)`（21 参数自动选 FSRS-6）后，新卡四档初始 stability 完全相同（0.2172 / 1.1771 / 3.2602 / 16.1507；difficulty 也一致）；10 步连续评分中 stability / difficulty / due 前几步差异 ≤1e-6，长序列有约 0.1% 级偏差（最大间隔封顶：旧实现 stability 保留 36560.16，fsrs_dart 封顶 36500，但 due 都到 36500 天）；使用训练后的参数时，长序列个别步骤偏差约 0.1%–1%（如 due 相差 1 天/1440 分钟）。
- **默认参数不同**（关键风险）：
  - 当前 App 的 `fsrs 2.0.1`：`0.2172, 1.1771, 3.2602, 16.1507, 7.0114, ...`
  - `fsrs_dart` 的 `FsrsVersion.v6` 默认：`0.212, 1.2931, 2.3065, 8.2956, 6.4133, ...`（与 fsrs-rs 7.0.0 一致）
  - 因此如果直接把调度器切到 `fsrs_dart` 且不传旧参数，新卡间隔会变化（例如首次 Good 的 stability 3.2602→2.3065、首次 Easy 16.1507→8.2956）；**不能静默切换**，需要单独的默认值迁移与用户数据对照决策。
- `fsrs` 2.0.1 的 `Scheduler(parameters: trained.parameters)` 能接受 fsrs-rs 训练出的 21 个参数（通过校验），说明「只接优化器、保留现有 Dart 调度器」在 API 上可行；但长期间隔会有小幅差异，需评估是否可接受或改为全量迁移。

### 2.3 数据门槛与异常

- 本地真实快照（40 个 item）调用优化器抛：
  `FsrsNotEnoughDataException: computeParameters: the training set has too few usable reviews.`
- 合成前缀数据上的行为（非独立样本，仅看门槛量级）：
  - 20 / 40 个 item：返回默认模型（不发散）；
  - 80 / 150 个 item：`FsrsNotEnoughDataException`；
  - 300 / 600 / 1800 个 item：训练出非默认参数（主机 0–3ms）。
- 结论：UI 必须先统计可用日志/item 数并捕获异常；门槛不是简单线性，不能仅凭「日志 > 100」就启用。按现有 `review_logs` 表统计，96 条日志远不够训练。

### 2.4 训练效果（不能直接相信「能训练」）

- spike2（2000 条模拟日志生成自默认 FSRS-6 学习者，默认即时作答策略）：
  - 主机：default log loss `0.319742` → trained `0.321854`（RMSE bins `0.045106` → `0.049710`）；
  - Android release 探针（略有不同的样本生成分支）：default `0.319293` → trained `0.319475`；
  - 两次训练参数均明显偏离默认，但不是改善。
- spike3（8800 训练 item / 2200 留出 item）：
  - 训练集：`0.314103` → `0.313992`（几乎不变，略降）；
  - 留出集：`0.333318` → `0.334677`（变差）；RMSE bins 留出集 `0.058012` → `0.060456`；
  - 训练耗时 27ms（主机）。
- 解读：优化器本身很快、确实会寻找新参数，但在「由默认模型生成」的合成数据上出现过拟合/未见收益；**真实用户日志上的效果尚未验证**。产品实现应展示训练前后评估（理想为留出集）并要求确认后应用，保留旧权重与一键回滚，不能自动套用。

### 2.5 数据映射要点（接入前必须处理）

- `FsrsOptimizer.itemsFromLogs` 的关键输入：
  - 必须有 `cardId`（`review_logs.card_id IS NOT NULL`；孤儿日志跳过）；
  - `rating` 1–4 直接对应现库 `grade`；
  - `phaseBefore == null` 视为新卡并开启新历史：现库 `state_before == 0` → null；`1/2/3` → learning/review/relearning，并需填 `memoryBefore` 与 `lastReviewBefore`（构造校验；训练 item 只用 rating/phase/elapsed）；
  - `elapsed` 应为相邻两次 `reviewed_at` 的差值（Duration），**不要用 `elapsed_ms`（作答耗时）**，也不建议用现有 `elapsed_days`（本地日历日舍入）；首条新卡日志 elapsed 为 0；
  - `numRelearningSteps` 与 `enableShortTerm` 应对应卡片的牌组配置（当前 `DeckConfig.relearnStepsMin` 可配置），按牌组训练或限制样本；本 spike 用 `numRelearningSteps: 1`（默认一个 10 分钟重学步骤）。
- 适用样本只包含有可追溯起点（新卡首次复习）的历史；Anki 导入/重置/手动改期历史可能被跳过。
- 评估门槛（如「明显改善才允许应用」）属于产品决策；建议至少展示可用 item 数、默认/训练 log loss、涉及牌组的预计间隔变化。

## 3 结论与建议

### 可选路线

1. **只做权重导入/导出（不新增依赖）**
   - 在 `DeckConfig` 增加 21 个 FSRS-6 权重（校验范围/长度，可恢复默认），支持从 Anki/FSRS 优化器结果粘贴导入并导出；
   - 优点：零新包、无原生构建/供应链风险、可立即落地；缺点：不能 App 内自动训练。
2. **受控的实验性应用内优化器（推荐作为第二阶段）**
   - 新增 fsrs_dart 但仅使用 optimizer，保留现有 `FsrsV6Engine` 调度器；
   - 数据收集按牌组/真实 elapsed；先做可用数据门槛，在后台 isolate 运行；展示默认 vs 训练模型评估和实时间隔预览；用户确认后写入牌组权重，提供回滚；
   - 需先做/决定：默认权重是否保持旧值（建议先保持，不让 optimizer 静默改默认）；差异与回滚策略；构建供应链（vendor `libfsrs_dart` 或锁定 release，避免构建依赖 GitHub）；在真机用真实长期日志验证收益。
3. **全量迁移到 fsrs_dart（调度器 + 优化器）**
   - 可统一 FSRS-6 默认值、FSRS-7 与优化器语义；但会改变所有现有卡片间隔、需要迁移默认权重、重跑 FSRS 测试夹具和真机回归；fsrs_dart 目前仅 0.3.0、仓库 1 星，供应链与维护风险偏高，**不建议现在直接做**。

### 推荐

- 短期最稳妥：**先做路线 1（权重导入/导出 + 重置默认 + 长度/边界校验）**，不改默认调度，用户可用外部 Anki/FSRS 优化器结果。
- 若坚持应用内一键优化：按路线 2 做独立实验开关，默认关闭；只有当训练后评估确实优于默认（且可用数据足够）才允许应用；否则只提示「数据不足/收益不明显」，绝不自动写回。
- 继续收集真实日志后再决定是否值得把优化器放进正式版；本 spike 不构成「优化器能提升用户留存/记忆效果」的证据。

## 4 清理与边界

- 实验分支 `spike/fsrs-optimizer` 未推送；实验依赖 `fsrs_dart`/`native_toolchain_rust`/`toml` 未进入 `pending`，`pubspec.yaml`/`pubspec.lock` 已还原。本地实验前备份在 `build/backup_fsrs_spike_20261219/`（pubspec/lock/android 副本）。
- 未在 paper_space 正式 App 中接入优化器；未做真机真实日志训练；未构建/发布带优化器功能的 paper_space 包。
- 设备上的独立探针包已卸载；只读本地快照 `build/devcheck/dH.sqlite`，未读取/修改手机个人主库；未读取或输出凭据、卡片正文。
