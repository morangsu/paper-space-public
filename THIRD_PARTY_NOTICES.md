# 第三方组件与素材许可（Third-Party Notices）

本仓库**代码**采用 MIT 许可证（见 [LICENSE](LICENSE)）。以下随仓库分发或随 APK 打包的第三方组件、模型与素材，分别遵循其上游许可证；本项目不改变这些许可证，也不对其作任何担保。

## 随仓库分发的模型与二进制素材

| 组件 | 位置 | 来源 / 上游 | 许可证 |
|---|---|---|---|
| BGE small 中文嵌入模型（int8 ONNX） | `assets/models/bge-small-zh-int8.onnx` | `BAAI/bge-small-zh-v1.5` 的社区 int8 转换版（`Xenova/bge-small-zh-v1.5` 的 `onnx/model_int8.onnx`） | MIT（BAAI / FlagEmbedding） |
| BGE tokenizer | `assets/models/bge-tokenizer.json` | 同上 | MIT |
| PP-OCRv6 small int8 文本检测/识别模型 | `assets/models/ocr/small-int8/det.mnn`、`rec.mnn`、`dict.txt` | PaddleOCR / PaddlePaddle 的 PP-OCRv6 small int8 模型；MNN 格式由 RustO 项目提供（`rusto_flutter` 模型包） | Apache-2.0（PaddleOCR） |
| RustO 原生推理库 | `android/app/src/main/jniLibs/arm64-v8a/librusto.so` | `byrizki/rusto-rs` v0.4.1 Release 的 `rusto-android-release.aar`（手工解包，见 `docs/V3.4-选型.md`） | MIT（RustO）；其内置的 MNN 运行时为 Apache-2.0 |
| 图标素材 | `android/app/src/main/res/**/ic_launcher*`、界面图标 | heroicons（UI 图标基于该套件） | MIT（heroicons） |

> **不进仓库、运行时下载的模型**：Kokoro v1.1-zh int8（`kokoro-int8-multi-lang-v1_1`，Apache-2.0）由用户在「朗读与听写」中主动下载或导入，不随 APK/仓库分发；下载/导入时按固定 SHA-256 校验。详见 `docs/TTS朗读与模型下载.md`。

> 模型和二进制文件的上游版权归各自作者所有；再分发或商用前请以上游仓库的 LICENSE 原文为准。
> `RustO` 的 MNN 运行时与 ONNX Runtime 等原生库的许可同样受其上游文件约束。
> `third_party/` 下为 `flutter_tts`、`rusto_flutter`、`flutter_onnxruntime` 的本地兼容补丁副本（仅改 Android Gradle 构建脚本），许可证与 CHANGELOG 随包保留；见 `third_party/README.md`。

## 运行时 / 依赖库（主要）

| 组件 | 用途 | 许可证 |
|---|---|---|
| Flutter / Dart SDK | 应用框架 | BSD-3-Clause |
| `flutter_onnxruntime` + ONNX Runtime | 本地向量模型推理 | MIT（wrapper）+ MIT（ONNX Runtime） |
| `flutter_tts 4.2.5` | 系统 TTS 朗读 | MIT |
| `flutter_edge_tts 0.0.3` | Edge 在线朗读（可选） | MIT；其中 Edge v2 认证移植代码为 LGPL-3.0-or-later（见下文 LGPL 声明；许可证全文见 `LICENSES/GPL-3.0.txt` 与 `LICENSES/LGPL-3.0-or-later.txt`） |
| `flutter_azure_tts 1.0.0` | Azure 神经语音（可选，用户自带 Key） | MIT |
| `sherpa_onnx 2.0.4`（含 `sherpa_onnx_android_arm64`） | Kokoro 离线 TTS 推理 | Apache-2.0；其捆绑的 ONNX Runtime 原生库为 MIT；本项目构建时与 `flutter_onnxruntime` 的 ONNX Runtime 1.28.0 对齐，见 `docs/TTS朗读与模型下载.md` |
| `rusto_flutter` / `rusto` | 本地 OCR 推理 | MIT |
| `fsrs` 2.0.1 | FSRS-6 调度引擎 | MIT（Open Spaced Repetition） |
| `fsrs_dart` 0.3.0（含预编译 `libfsrs_dart` 原生库） | 实验性 FSRS-6 参数优化器（调用官方 `fsrs-rs` 7.0.0） | MIT（wrapper）；原生库 BSD-3-Clause（Open Spaced Repetition `fsrs-rs`） |
| `drift` / `sqlite3` | 本地 SQLite 数据层（`sqlite3` 自带原生库） | MIT |
| `flutter_riverpod`、`go_router`、`camera`、`image_picker`、`share_plus`、`file_picker`、`intl`、`material_ui`、`cupertino_icons` 等 Flutter 插件 | 应用功能 | 各自包内 LICENSE（主要为 BSD-3-Clause / MIT / Apache-2.0） |

完整依赖及锁定版本见 [pubspec.lock](pubspec.lock)；每个 Dart/Flutter 包的许可证全文随包保存在 pub 缓存 / 包归档内。应用内若展示「开源许可」页面，可直接读取 Flutter 的 LicenseRegistry 汇总。

## LGPL-3.0-or-later 组件声明（flutter_edge_tts）

本应用以 MIT 许可发布，包含 `flutter_edge_tts 0.0.3`（Edge 在线朗读，仅在用户明确开启后使用）。
其中 `lib/src/utils/edge_tts_utils.dart` 的 Edge v2 Sec-MS-GEC 认证实现改编自 rany2/edge-tts
（commit `bd44c1d1`），Copyright (C) 2025 rany <rany@riseup.net>，按 GNU Lesser General Public
License v3 或更高版本授权；该包其余代码为 MIT，完整包声明见 `third_party/flutter_edge_tts/NOTICE` 与 `LICENSE`。

- **许可证全文**：`LICENSES/GPL-3.0.txt`（GNU GPL v3）与 `LICENSES/LGPL-3.0-or-later.txt`（GNU LGPL v3）；
  两者也随 APK 打包，可在「设置 → 关于 → 查看开源许可与对应源码」离线查看。
- **对应源码（未修改，随仓库固定）**：`third_party/flutter_edge_tts/`（版本 0.0.3；
  pub 归档 SHA-256 `542dbeebfe46009cd02d41d58435e4a22ff00e3e8b1ef8ee111b0177a49f57ed`；
  `edge_tts_utils.dart` SHA-256 `86326ebb0174dc4b81aec3383ad938e989a30ed41b90e4a7be4bc0fdfde15384`）。
  应用通过 `dependency_overrides` 直接以该源码构建。
- **应用完整源码**：<https://github.com/morangsu/paper-space-public>（MIT；允许为重建/重新链接而修改）。
- **重建与安装说明**：`docs/LGPL合规复核.md`（修改库源码、签名、备份/安装与恢复步骤）。
- **发布对应关系**：Release tag 必须指向实际构建 APK 的提交，并在 Release 页面链接本声明；
  当前尚未发布的 `pending` 包不构成对外发布版本。

该声明与工程材料不构成法律意见；如用于商业发行或对合规有疑问，请由专业律师复核 LGPL §4/§6 与 User Product 安装信息要求。

## 说明

- 应用不包含任何第三方用户的个人数据；仓库内的测试记录、文档截图路径等已做过发布前脱敏。
- 若发现遗漏的第三方署名或许可信息，请在 issue 中指出，我们会尽快补充。
- `flutter_edge_tts 0.0.3` 的 Edge v2 认证移植代码为 LGPL-3.0-or-later（上游仓库 <https://github.com/Moosphan/flutter_edge_tts>）。该依赖为可选引擎，但代码会随 Flutter/Dart AOT 一起编译进 APK；本次已按 LGPL §4 的 4(d)(0) 路线准备对应源码、许可全文、应用内声明与重建/替换说明，详见 `docs/LGPL合规复核.md`。
