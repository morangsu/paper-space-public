# Bug 与安全检查（2026-12-20，v3.24.0 后）

> 范围：`pending` 分支（基于已发布 v3.24.0 + 文档提交），覆盖 v3.24 改动（原生手写、Azure TTS、同步安全、模型安装）、导入/恢复、AI/TTS 网络、Android 权限与常见 Web/文件/CSV 注入面。
> 方法：`flutter analyze --no-pub`、`dart analyze --fatal-infos lib test`、全量 `flutter test --no-pub --coverage`、`git grep` 危险模式/密钥模式、人工代码审查与本地构建/APK 校验。不是独立安全审计或渗透测试。

## 1 已修复问题

| # | 严重度 | 位置 | 问题 | 修复与回归 |
|---|---|---|---|---|
| 1 | 高 | `lib/features/cards/media_store.dart` | `media:` 引用直接 `p.join` 文件名，`media:../...` 可逃出 `media/` 目录：`resolve` 读到应用私有目录其它文件，`delete` 删除其它文件，`writeNamed` 的旧校验只拦斜杠且恢复入口可被恶意备份利用 | 新增 `isSafeMediaName`（拒绝空、`.`/`..`、`/`、`\\\\`、NUL），`refToName` 只返回安全单层名；`test/media_store_test.dart` 新增读/删/写穿越回归 |
| 2 | 高 | `lib/features/practice/practice_export.dart`、`practice_import.dart` | 打印版 HTML 把 `data:image/...` 原样放进 `<img src="...">`，恶意题库 JSON 可用 `data:image/png;base64" onerror=...` 做属性注入/HTML 注入；导入侧对 MIME 前缀几乎不设限 | 仅接受 png/jpeg/jpg/gif/webp + `;base64` + 合法 base64，导出时再转义；`practice_p2_test.dart`、`practice_parser_test.dart` 新增注入样本回归 |
| 3 | 中 | `lib/features/settings/backup_models.dart`、`restore_service.dart` | 导出曾包含 `sync_webdav_url/user`、`ai_cloud_base_url`；恢复只跳过 UI 偏好，不跳过 `backupExcludedSettingKeys`，恶意/旧备份可注入 `sync_webdav_password`、伪造 deviceId 与端点配置 | 导出排除 WebDAV 端点与 AI Base URL；恢复同样跳过所有排除键；`backup_format3_test.dart` 与 `restore_service_test.dart` 增加断言 |
| 4 | 中 | `lib/features/ai/ai_client.dart`、`ai_settings_page.dart` | AI Base URL 没有协议校验，用户填 `http://...` 时 API Key 会随明文请求发送 | 新增 `aiBaseUrlValidationError`：必须 HTTPS，仅本机回环允许 http，拒绝 userinfo；客户端请求前与设置保存前双校验；`ai_client_test.dart` 新增测试（不发请求） |
| 5 | 中 | `lib/features/tts/azure_tts_engine.dart`、`tts_settings_page.dart` | Azure Region 直接拼进主机名，允许 `/`、`@` 等字符，可能改变 URL 解析并把 Key/文本发往非预期主机 | Region 限定字母/数字/连字符（首尾非连字符、最长 63）；引擎与保存/测试连接前校验；`tts_settings_page_test.dart` 新增非法 Region 回归 |
| 6 | 中 | `third_party/flutter_azure_tts/lib/src/ssml/ssml.dart` | 卡片正文未做 XML 转义；含 `&`/`<`/`>` 时产生非法 SSML，甚至被 Azure 当作标签解析 | SSML 文本统一转义 `&`/`<`/`>`；`azure_tts_ssml_test.dart` 新增用例 |
| 7 | 中 | `lib/features/practice/practice_stats.dart` | CSV 导出未中和公式前缀；外部导入题库的章节/题干/答案解析以 `= + - @` 开头时，在 Excel/WPS/Sheets 可能被当公式执行 | `_csvCell` 在首个非空白字符为 `=+-@` 时加 `'` 前缀；`practice_grade_stats_test.dart` 新增用例 |
| 8 | 中 | `lib/features/sync/webdav_sync_provider.dart`（v3.24.0 已发布代码） | 回环判定用 `host.startsWith('127.')`，`127.0.0.1.evil.example` 被误认回环，允许明文 HTTP 绕过 HTTPS 限制 | 改为严格四段十进制 IPv4 且首段 127，或 localhost/::1；`webdav_sync_provider_test.dart` 增加绕过样本 |
| 9 | 低 | `android/app/src/main/AndroidManifest.xml` | `camera_android_camerax` 带入未使用的 `RECORD_AUDIO`、`WRITE_EXTERNAL_STORAGE`、`READ_EXTERNAL_STORAGE` 权限 | 用 manifest merger `tools:node="remove"` 移除；构建后用 `aapt2 dump badging` 确认 APK 只剩 CAMERA/INTERNET/通知/闹钟等实际权限 |
| 10 | 低 | `lib/core/widgets/native_text_field.dart` | `MethodChannel.invokeMethod` 多处 unawaited，平台 view 已销毁/快速切页时可能产生未处理异步异常 | 统一走 `_invokeNative` 捕获 `MissingPluginException`/`PlatformException`；原生路径仅 release，主机测试覆盖不到 |

## 2 验证

- `flutter analyze --no-pub`：No issues；`dart analyze --fatal-infos lib test`：No issues。
- `flutter test --no-pub --coverage`：**839 通过 / 4 跳过**（4 个 live 同步用例默认跳过）；`lib/**`（剔除生成代码）覆盖率 **66.3%**。
- 发布 release 构建：`paper-space-3.24.1.apk`，**96,893,915 字节**，SHA-256 `111e1b59ca5256b2ae9e816208d80b16888886f411a22b925f5f5b401c2a4856`，版本 `3.24.1+34`（已发布）；正式签名证书 SHA-256 `25b3dbfc…`，APK 只含 arm64-v8a。
- `aapt2 dump badging` 确认 APK 不再声明 `RECORD_AUDIO` / `WRITE_EXTERNAL_STORAGE` / `READ_EXTERNAL_STORAGE`；保留 CAMERA / INTERNET / POST_NOTIFICATIONS / RECEIVE_BOOT_COMPLETED / 精确闹钟 / VIBRATE / ACCESS_NETWORK_STATE。
- CI：审查修复 run `50596654317`（head `7a58f3e`，push 到 `pending`）`analyze-and-test` success；发布 PR #11 run `50597738779` 两个 job success；main run `50599000083` `analyze-and-test` success、`guard-main` run `50599000045` success。
- 发布：PR #11 合并 `main`（`f3dce3f`），tag `v3.24.1`，GitHub Release <https://github.com/morangsu/paper-space-public/releases/tag/v3.24.1>；vivo V2148A / 华为 DBY-W09 覆盖安装 v3.24.1+34 后冷启动 587 ms / 315 ms，无 FATAL / E/flutter。

## 3 未修改的残余风险 / 建议

- 同步包/导入包未做端到端大小压测：同步 provider 会整体读取文本，超大对端包可能造成内存压力；建议后续为同步包设定合理上限（需兼容大库）并做内存测试。
- 备份/APKG 的 zip 解压上限检查在解码流程中，未做专门 zip bomb 压测；已限制单条 50MB/总量 200MB，但建议用真实超大压缩包补测。
- 本地数据库与 `.paperbak` 明文（既有设计），依赖设备锁屏/系统加密；无独立安全审计、无证书固定、无线上崩溃/同步遥测。
- 原生 `EditText`/PlatformView 只在 release 生效，集成测试与主机测试不覆盖；真实 M-Pencil 全字段体验仍需用户手动验证。
- 本次审查未发现 SQL 字符串拼接注入、常见 token/私钥明文入库或日志打印密钥；密钥继续走 secure storage / Keystore。
