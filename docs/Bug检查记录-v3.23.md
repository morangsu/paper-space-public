# Bug 检查记录（2026-12-19）

> 分支 `pending`，版本仍为 `3.22.0+31`（未合并 main、未发布）。本轮以近期改动为主做回归与人工代码审查，不是完整安全审计。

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

## 3 回归与发布包验证

- `flutter test --no-pub test/practice_exam_page_test.dart`：7 通过（含新增 1 条）。
- `flutter test --no-pub test/tts_settings_page_test.dart`：新增后 7 通过。
- release APK：**96,762,927 字节 / 92.3MB**，SHA-256 `0564454a93312868174dc400817755f9fd0c642a4f1667862890d618b9b895c8`，版本 `3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a；APK 内无 `LICENSES/` assets。
- vivo V2148A：先备份 app 数据到 `build/backup_phone_bugfix_20261219/data.tar`（147,456 字节），按用户要求以 root 执行 `pm install -r --skip-verification` 安装成功；冷启动 `Status: ok`、TotalTime 601 ms，SQLite/WAL 保留。
- GitHub Actions run `50485956845`（head `76698ee`）：`analyze-and-test` success（3 分 43 秒），push 时 `build-release-apk` skipped。

## 4 未修改的观察（风险提示，不是已复现 bug）

- **同步包 KDF 参数上限可被远端放大**：`SyncEnvelope.parse` 允许 Argon2id 最高 256 MiB / 10 次 / 16 并行、PBKDF2 最高 10,000,000 次；同步目录里的恶意/异常包在输入口令前就可能造成较高 CPU/内存消耗。当前不贸然改协议上限（可能影响未来参数），后续可评估把上限收紧到实际使用的范围。
- **模型安装 fallback 非原子**：`SherpaModelManager._installArchive` 先删旧模型再 rename；极少数 rename 失败改 copy 且 copy 中途失败时可能留下不完整目录。app 内下一轮会重新校验完整性；如要严格保证“失败保留旧模型”，需改成 staging + 原子替换/回滚。
- Edge 移除后旧库中的 `tts_edge_voice` 键仍会留在 SQLite（不再读取/写入，不影响功能），不清理是为了避免无意义的数据迁移。

## 5 结论

本轮修复了 2 个可复现/可构造的真实问题（模拟考自动交卷失败循环、TTS 音色列表跨引擎污染），并补充了回归测试。其余审查区域未发现新的确定性崩溃或数据破坏问题；上述观察项留作后续风险决策。