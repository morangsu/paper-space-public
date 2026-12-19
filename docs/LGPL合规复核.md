# 决策记录：移除 flutter_edge_tts（历史 LGPL 复核）

> 日期：2026-12-19。分支 `pending`，版本仍为 `3.22.0+31`（未合并 main、未发布）。
> 本文保留 2026-12-19 对 `flutter_edge_tts 0.0.3` 的 LGPL-3.0-or-later 工程复核记录；当前决定是**移除 Edge 在线引擎**。

## 1 最终决定

**移除 `flutter_edge_tts` 及 Edge 在线朗读能力**，不再作为应用引擎。原因：

- `flutter_edge_tts 0.0.3` 的 Edge v2 Sec-MS-GEC 认证片段（`lib/src/utils/edge_tts_utils.dart`）为 LGPL-3.0-or-later（Copyright (C) 2025 rany），包其余为 MIT；Dart AOT 会把依赖静态编入 `libapp.so`，不适用 LGPLv3 §4(d)(1) 的共享库路线，只能走 §4(d)(0) 的对应源码/完整应用源码/重建说明路线。
- 该路线虽可准备（见 §2），但对外发布仍需律师复核，且每次发布都要维持源码、tag、重建/安装说明和许可声明的一致；长期维护成本高于其价值。
- Edge 是非官方端点，可能随微软协议变化而失效，服务条款/接口授权风险独立于 LGPL。
- 移除后保留系统语音（默认）、Azure（用户自带 Key 的官方云端）与 Kokoro 离线（模型按需下载/导入）三个引擎，覆盖主要场景，且不再分发 LGPL 代码。

## 2 历史复核摘要（移除前已完成过的工程路线）

若未来重新评估保留 Edge，需要重新完成以下全部事项，不能只凭本次历史记录继续：

1. **对应源码**：在仓库内固定未修改的 `flutter_edge_tts 0.0.3` 库源码（pub 归档 SHA-256 `542dbeebfe46009cd02d41d58435e4a22ff00e3e8b1ef8ee111b0177a49f57ed`；`edge_tts_utils.dart` SHA-256 `86326ebb0174dc4b81aec3383ad938e989a30ed41b90e4a7be4bc0fdfde15384`），构建直接使用，并允许用户修改后重建。
2. **许可证全文**：GNU GPLv3 与 GNU LGPLv3 全文随仓库/APK 分发（历史尝试中曾使用 `LICENSES/GPL-3.0.txt` 与 `LICENSES/LGPL-3.0-or-later.txt`）。
3. **应用内 prominent notice 与版权声明**：关于页与 LicensePage 条目需包含版权 `Copyright (C) 2025 rany <rany@riseup.net>`、LGPL 声明、GPL/LGPL 全文与源码/重建指引。
4. **§4(d)(0) 完整应用源码与重建/替换说明**：完整应用源码（MIT）、修改库源码后的构建命令、签名/安装/数据备份恢复步骤；应用不限制修改版运行。
5. **§4(e)/§6**：确认是否触发 User Product 的 Installation Information 要求，并取得律师意见。
6. **发布对应关系**：Release tag 必须指向实际构建 APK 的提交，并在 Release 页面链接声明/对应源码。

历史工程复核曾经按上述 §4(d)(0) 准备过材料并提交 `3075a47`；随后决定移除，因此 `third_party/flutter_edge_tts/`、`LICENSES/`、`lib/core/license_notices.dart`、Edge 引擎与 LGPL 专用测试均已删除。

## 3 移除后的当前状态

- `pubspec.yaml` / `pubspec.lock` 不再包含 `flutter_edge_tts` 及其传递依赖 `audio_decode`；`third_party/` 仅保留 Built-in Kotlin / newDsl 补丁包。
- TTS 引擎：系统语音（默认）、Azure（需用户 Key/Region 与显式同意）、Kokoro 离线（模型由用户下载/导入）。
- 旧设置 `tts_engine=edge` 会由 `TtsEngineKind.fromWire` 回退到系统语音；`tts_edge_voice` 键不再读写（保留在旧数据库里也不影响运行）。
- 设置 → 关于保留通用“开源许可”入口与 Flutter `LicensePage`；不再有 LGPL 专用声明。
- `THIRD_PARTY_NOTICES.md` 已移除 Edge/LGPL 声明；`README.md`、`docs/TTS朗读与模型下载.md`、`docs/交接-v3.23.md` 与测试已同步。

## 4 当前边界

- Edge 在线朗读不再可用；需要免费在线音色的用户需改用系统语音、Azure（自己的 Key）或 Kokoro 离线。
- 若未来重新引入任何 LGPL/AGPL 依赖，必须重新做本文件 §2 的合规评估，并在此之前不要发布带该依赖的官方包。