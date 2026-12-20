# Bug 检查记录（2026-12-19）

> 分支 `pending`，版本仍为 `3.22.0+31`（未合并 main、未发布）。本轮以近期改动为主做回归与人工代码审查，不是完整安全审计。
>
> 后续更新（2026-12-19 晚，发布收口）：版本已升 `3.23.0+32`；追加修复 Kokoro 模型解压阻塞主线程导致的闪退（见 §2 #3）。
> 后续更新（2026-12-20，v3.24 成熟度加固）：§4 的 KDF 参数上限与模型安装非原子两项已完成加固，见下。

## 1 检查范围与方法

- `dart analyze --fatal-infos`：No issues。
- `flutter analyze --no-pub`：No issues。
- `flutter test --no-pub`：**802 通过 / 4 跳过**（4 个真实同步 live 用例按环境变量跳过）。
- 人工审查：TTS 服务/设置/缓存/模型管理器、模拟考与弱点分类、FSRS 优化器、同步加密与信封解析、默写/听写、Edge 移除后的旧设置回退。
- release 构建、APK 内容/签名核对、vivo V2148A root 覆盖安装与冷启动。

## 2 发现并修复的问题

| # | 严重度 | 位置 | 现象与触发条件 | 修复 | 回归测试 |
|---|---|---|---|---|---|
| 1 | 中 | `lib/features/practice/practice_exam_page.dart` `_submitExam` catch | 限时考试到点自动交卷时若落库失败（磁盘满、存储异常），catch 无条件 `_startTimer()`；此时剩余时间已 ≤0，`_startTimer()` 立即 post-frame 再次自动交卷，形成失败重试循环、持续弹错误提示。 | 只有剩余时间 >0 才重启计时器；时间已到且交卷失败时保留当前页，用户可手动点「交卷」重试。 | `test/practice_exam_page_test.dart` 新增 `到点自动交卷失败后不自动重试，保留页面可手动交卷`（用一次性失败的仓库断言 save 次数不再增加、成绩页不出现）。 |
| 2 | 中 | `lib/features/tts/tts_settings_page.dart` `_loadVoices` / `_selectEngine` | 系统音色列表读取中切换引擎（例如刚点刷新又切到 Azure），旧请求完成后仍写入 `_voices` 并清空 `_voicesLoading`，把上一引擎的音色列表污染到新引擎的音色下拉框。 | 增加 `_voicesRequest` 代次；`_loadVoices` 只接受当前请求结果，`_selectEngine` 切换时递增代次并复位 loading。 | `test/tts_settings_page_test.dart` 新增 `切换引擎后，旧的音色读取结果不会污染新引擎`（Completer 延迟旧请求，切 Azure 后完成旧列表，断言旧音色不出现）。 |
| 3 | 高 | `lib/features/tts/sherpa_model_manager.dart` `_installArchive` / `download` | 用户真机反馈「Kokoro 模型下载完成后导入前闪退」。`archive` 的 bzip2 解压 147MB→约 215MB 在 UI isolate 执行，阻塞主线程触发 ANR（logcat 可见 signal 3 与进程重启），解压目录只到约 126MB；且 `.download.part` 已完整时仍会删除并重新下载 147MB。 | 解压改到 `Isolate.run` 后台 isolate；启动时清理上次残留的 `extract_*` 目录；完整且 SHA-256 通过的 `.part` 直接安装，不再重下。 | `test/sherpa_model_manager_test.dart` 新增 `完整且校验通过的部分文件直接安装，不再重新下载`、`完整但校验失败的部分文件会被删除并重新下载`；全量 **820 通过 / 4 跳过**。真机：修复包覆盖安装后，模型从完整 `.part` 安装成功，中文/英文试听生成 WAV，进程未重启、无崩溃日志。 |
| 4 | 低 | `lib/features/ai/ai_settings_page.dart` `_localModelBlock` | 设置 → AI 的本地模型卡片仍把 `PP-OCRv6_small` 显示为「v3 开放」+ 禁用图标，实际 OCR 已在 v3.4 提供，属于过期状态文案。 | 改为「已就绪」+ 成功图标，并补「本地 OCR 已启用（PP-OCRv6 small int8，不联网）」。 | `test/ai_session_list_test.dart` 新增 `设置·AI 本地模型显示 OCR 已就绪，不再显示 v3 开放`；全量 **820 通过 / 4 跳过**。 |

## 3 回归与发布包验证

- `flutter test --no-pub test/practice_exam_page_test.dart`：7 通过（含新增 1 条）。
- `flutter test --no-pub test/tts_settings_page_test.dart`：新增后 7 通过。
- release APK（发布收口修复后）：**96,828,487 字节 / 92.3MB**，SHA-256 `f327a7c8591a5109767b6de0a3b9f430c93184e315bc78a78c0f9fc95540cf0c`，版本 `3.23.0+32`，正式签名 `25b3dbfc…`，arm64-v8a；APK 内无 `assets/flutter_assets/LICENSES/` assets。
- vivo V2148A：先备份 app 数据到 `build/backup_phone_bugfix_20261219/data.tar`（147,456 字节），按用户要求以 root 执行 `pm install -r --skip-verification` 安装成功；冷启动 `Status: ok`、TotalTime 601 ms，SQLite/WAL 保留。
- 发布收口 CI：run `50495393985`（head `163ea28`）`analyze-and-test` / `build-release-apk` 均 success；Kokoro 修复后的最终提交 CI 结果见 `docs/交接-v3.23.md` §7。

## 4 未修改的观察（风险提示，不是已复现 bug）

- **同步包 KDF 参数上限可被远端放大（v3.24 已修复）**：原 `SyncEnvelope.parse` 允许 Argon2id 最高 256 MiB / 10 次 / 16 并行、PBKDF2 最高 10,000,000 次。现收紧为当前生产参数（Argon2id 64 MiB / 3 次 / 4 并行、PBKDF2 210000 次），超出即 `SyncFormatException`；同步包版本 3 仍兼容。新增 `test/sync_crypto_test.dart` 边界回归。
- **模型安装 fallback 非原子（v3.24 已修复）**：原 `SherpaModelManager._installArchive` 先删旧模型再 rename/copy。现改为同目录 staging 完成后用 backup 替换，失败保留旧模型；启动安装前恢复上次中断的 backup 并清理残留 staging。新增 `test/sherpa_model_manager_test.dart` 2 条回归（不完整新包保留旧模型、中断现场恢复）。
- Edge 移除后旧库中的 `tts_edge_voice` 键仍会留在 SQLite（不再读取/写入，不影响功能），不清理是为了避免无意义的数据迁移。

## 5 结论

本轮共修复 3 个真实问题（模拟考自动交卷失败循环、TTS 音色列表跨引擎污染、Kokoro 模型解压阻塞主线程导致闪退），并补充了回归测试。其余审查区域未发现新的确定性崩溃或数据破坏问题；上述观察项留作后续风险决策。
