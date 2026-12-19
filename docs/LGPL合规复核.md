# LGPL-3.0-or-later 合规复核（flutter_edge_tts）

> 基线：2026-12-19，分支 `pending`，版本仍为 `3.22.0+31`（未合并 main、未发布）。
> 本文是工程侧合规复核与材料清单，**不是法律意见**；对外发布前建议由专业律师复核 LGPL §4/§6（尤其是 User Product 安装信息）后再下最终法律结论。

## 1 结论摘要

**工程路线：按 LGPLv3 §4(d)(0) 准备“对应源码 + 完整应用源码 + 可重建/替换说明”**，而不是依赖动态库机制（原生 Android/Dart AOT 下不适用 4(d)(1)）。

- 组件：`flutter_edge_tts 0.0.3` 中 `lib/src/utils/edge_tts_utils.dart` 的 Edge v2 Sec-MS-GEC 认证实现，`LGPL-3.0-or-later`，Copyright (C) 2025 rany。该包其余代码为 MIT。
- 应用：MIT；Flutter/Dart AOT 把该 Dart 依赖一并编译进 `libapp.so`，没有独立可替换的 `.so`。
- 已落实：仓库内固定未修改的库源码并由构建直接使用；GPLv3 与 LGPLv3 全文；应用内“关于”页的 prominent notice 与离线许可页；版权声明；修改库源码后重建/签名/安装/恢复的步骤。
- 尚未关闭：**对外 Release 的 tag 与 APK 必须指向同一提交**（并链接本声明），以及**律师意见/商业发行前法律复核**。当前 `pending` 构建不是发布包。

## 2 组件事实

| 项目 | 事实 |
|---|---|
| 上游包 | `flutter_edge_tts 0.0.3`（Moosphan/flutter_edge_tts，<https://github.com/Moosphan/flutter_edge_tts>） |
| LGPL 片段 | `lib/src/utils/edge_tts_utils.dart` 中从 `// Copyright (C) 2025 rany` 起的 v2 Sec-MS-GEC 实现（原文件头 1–125 行为 MIT 的通用工具） |
| 上游来源 | 改编自 rany2/edge-tts 的 DRM token 实现（commit `bd44c1d1`，<https://github.com/rany2/edge-tts>） |
| 许可证 | 包整体 MIT；上述片段 LGPL-3.0-or-later（见 `third_party/flutter_edge_tts/NOTICE` 与 `LICENSE`） |
| pub 归档 | `pubspec.lock` 原 hosted 条目 SHA-256 `542dbeebfe46009cd02d41d58435e4a22ff00e3e8b1ef8ee111b0177a49f57ed` |
| 关键源码 SHA-256 | `edge_tts_utils.dart` `86326ebb0174dc4b81aec3383ad938e989a30ed41b90e4a7be4bc0fdfde15384` |
| 捆绑方式 | `pubspec.yaml` 的 `dependency_overrides.flutter_edge_tts` 指向 `third_party/flutter_edge_tts`（源码与上游逐字节一致，仅未带入 example/doc/test） |
| 许可文本 SHA-256 | `LICENSES/GPL-3.0.txt` `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`；`LICENSES/LGPL-3.0-or-later.txt` `e3a994d82e644b03a792a930f574002658412f62407f5fee083f2555c5f23118` |

许可正文取自官方：<https://www.gnu.org/licenses/gpl-3.0.txt>、<https://www.gnu.org/licenses/lgpl-3.0.txt>；
上游包自带的 `LICENSES/LGPL-3.0.txt` 首行多了一个 `+`，根目录 `LICENSES/` 已改为官方文本。

## 3 逐条核对（LGPLv3 §4）

| 条款 | 要求摘要 | 当前落实 | 状态 |
|---|---|---|---|
| §4(a) | 每份 Combined Work 附 prominent notice：使用了该 Library，且 Library 及其使用受 LGPL 约束 | 关于页新增“开源许可与 LGPL 声明”卡片；`THIRD_PARTY_NOTICES.md`、README、应用内 LicensePage 条目均声明 | 已落实 |
| §4(b) | 随附 GNU GPL 与 LGPL 副本 | `LICENSES/GPL-3.0.txt` + `LICENSES/LGPL-3.0-or-later.txt`；作为 assets 打进 APK，关于页按钮可离线查看；仓库同文件 | 已落实 |
| §4(c) | 运行中显示版权声明时，包含 Library 的版权声明并指向 GPL/LGPL 副本 | 应用内 LicensePage 条目含 `Copyright (C) 2025 rany <rany@riseup.net>`，并拼接 GPLv3/LGPLv3 全文 | 已落实 |
| §4(d)(0) | 提供 Minimal Corresponding Source，以及可用于重组合/重新链接的 Corresponding Application Code | 库源码固定于 `third_party/flutter_edge_tts/` 并由构建直接使用；完整应用源码在公开仓库（MIT）；`docs` 给出修改/重建步骤 | 工程材料已落实；发布 tag 待绑定 |
| §4(e) | 如落入 GPLv3 §6 的 Installation Information 要求，提供安装修改版所需信息 | 已给出：备份、修改库源码、构建、签名、卸载/安装、恢复备份；应用无完整性校验或签名锁定。**是否触发 User Product 条款需律师判断** | 已提供；法律触发条件待复核 |
| 不得限制修改/调试 | 不得限制修改 Library 及为调试而反向工程 | 应用没有 anti-tamper、Play Integrity 或签名自校验；MIT 应用代码允许修改；但 Microsoft Edge 服务条款/接口授权是独立于 LGPL 的另一风险 | 应用侧未见限制；服务风险另列 |

### 3.1 为什么选 4(d)(0) 而不是 4(d)(1)

Flutter 的 Dart AOT 把 Dart 代码（含 `flutter_edge_tts` 的 LGPL 片段）编进应用自身的 `libapp.so`，没有可在运行时替换的独立 Library 动态库，因此不满足 4(d)(1) 的“合适的共享库机制”。4(d)(0) 要求同时提供库的 Minimal Corresponding Source 与完整应用代码，使用户可以修改库源码后重新构建 Combined Work；本项目采用此路线。

## 4 应用内与仓库材料

| 材料 | 位置 | 作用 |
|---|---|---|
| 应用内声明与按钮 | 设置 → 关于 → “开源许可与 LGPL 声明” / “查看开源许可与对应源码” | §4(a)(c)；进入 Flutter `LicensePage` |
| LGPL 声明注册 | `lib/core/license_notices.dart`（`main()` 注册） | 提供 `flutter_edge_tts (LGPL-3.0-or-later portion)` 条目；完整拼接 GPL/LGPL 文本 |
| 许可证全文 | `LICENSES/GPL-3.0.txt`、`LICENSES/LGPL-3.0-or-later.txt`，并列入 `pubspec.yaml` assets | §4(b)；APK 内离线可读 |
| 库对应源码 | `third_party/flutter_edge_tts/`（lib、pubspec、LICENSE、NOTICE、README、CHANGELOG、包内 LICENSES） | §4(d)(0) Minimal Corresponding Source；构建实际使用 |
| 应用对应源码 | 本仓库 <https://github.com/morangsu/paper-space-public>（MIT，`pubspec.lock` 固定依赖） | §4(d)(0) Corresponding Application Code |
| 第三方声明 | `THIRD_PARTY_NOTICES.md` 的“LGPL-3.0-or-later 组件声明” | 对外声明、版权、源码链接与发布 tag 要求 |
| 守卫测试 | `test/license_compliance_test.dart`、`test/tts_license_notice_test.dart` | 防止许可证文本、源码、override、assets 接线丢失 |

## 5 修改库并重新构建（给用户/被许可方的步骤）

1. 备份应用数据：应用内「数据与隐私」导出 `.paperbak`（若需保留原有数据）。
2. 获取应用源码：克隆 <https://github.com/morangsu/paper-space-public> 并检出对应 Release tag。
3. 修改 `third_party/flutter_edge_tts/lib/src/utils/edge_tts_utils.dart`（或包内其他文件）。`pubspec.yaml` 已通过 `dependency_overrides` 指向该目录，**不需要改应用代码**。
4. 构建：

   ```bash
   export PUB_HOSTED_URL=https://pub.flutter-io.cn
   flutter pub get --offline
   flutter build apk --release --no-pub
   ```

   若没有仓库外的正式签名材料，项目会按现有配置回退到本机 debug 签名；也可以使用自己的 keystore 签名。
5. 因为自建签名的包与官方包不同签名，通常需要先卸载官方包再安装自建包（会清应用私有数据，先完成第 1 步）；也可在修改 `applicationId` 后以独立包名并存安装（需自行调整构建配置）。
6. 重新打开应用并恢复 `.paperbak`。应用内没有签名/完整性校验来阻止这种修改版运行。

上述步骤即是当前的 Installation Information；不要求 root。测试机如遇安装包校验拦截，可按用户授权在测试设备上绕过，但这不是合规前提。

## 6 对外发布时必须补齐（尚未完成）

- [ ] 发布前确认 `git status` 干净，给实际构建 APK 的提交打 Release tag（如 `v3.23.0`），确保 tag 源码包含本文件、`third_party/flutter_edge_tts/`、`LICENSES/` 与 `pubspec.lock`。
- [ ] GitHub Release 说明链接：应用源码、LGPL 声明/`THIRD_PARTY_NOTICES.md`、`docs/LGPL合规复核.md`；如用生成源码包，同时附上或链接对应源码归档。
- [ ] 发布包构建后检查 `libapp.so`/assets 与 App 内许可页（见 §7）并再次跑全量测试。
- [ ] 取得律师意见（至少确认 §4(d)(0) 的材料形式与 §4(e) 是否因 Android 分发触发 Installation Information/User Product 要求）。
- [ ] 若非商业个人项目且不愿承担上述义务，另一条路线是不在官方包中启用 Edge（移除 `flutter_edge_tts` 依赖与 Edge 引擎），从源头消除 LGPL 依赖。

## 7 验证命令与已做检查

- `flutter analyze --no-pub` → No issues。
- `flutter test --no-pub` → 见 `docs/交接-v3.23.md` 当前基线；新增许可证守卫与关于页测试。
- `grep`/测试确认：`pubspec.yaml` 中 `flutter_edge_tts` override 指向 `third_party/flutter_edge_tts`；`pubspec.lock` 中该包 `source: path`；assets 包含两份许可文本。
- release 构建后检查 APK 内含 `LICENSES/GPL-3.0.txt`（35,149 字节）与 `LICENSES/LGPL-3.0-or-later.txt`（7,652 字节），并核对 `aapt2`/签名/版本：
  2026-12-19 晚构建 **97,024,023 字节**，SHA-256 `cf3b56d5b8aa769816d88185a9b97ebf5842128fbee25b2adf7579e5a4a9f71c`，版本 `3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a；APK 内 `assets/flutter_assets/LICENSES/` 下两份文本已核对存在且首行为 GNU 官方文本。
- 应用内人工检查：设置 → 关于卡片文案与按钮 → `LicensePage` 出现 `flutter_edge_tts (LGPL-3.0-or-later portion)` 条目，点开可读 GPL/LGPL 全文与版权声明。组件测试 `test/about_version_test.dart` 已走通到 `LicensePage`；`test/license_compliance_test.dart` 已校验条目构造与 assets 文本；真机上的人工点开仍可由用户复核。
- vivo V2148A：先备份 `build/backup_phone_lgpl_20261219/data.tar`（147,456 字节），按用户授权以 root `pm install -r --skip-verification` 安装成功；冷启动 `Status: ok`、TotalTime 751 ms，SQLite/WAL 数据保留。

## 8 与 LGPL 无关但需一并决策的 Edge 风险

- Edge 是不公开/非官方端点，可能随时更换 token 协议或停用，且依赖公开端口匿名访问 Microsoft 服务；这与 LGPL 合规是两件事。
- 发布前仍需决定：接受该上游服务风险并启用 Edge，或把 Edge 从官方 APK 中移除；用户禁用/无需 Edge 时不应影响系统语音、Azure、Kokoro 离线。
- Microsoft 服务条款/商标/接口授权是否允许此类调用，本复核未作判断，需另行确认。