# TTS 朗读与模型下载（v3.23.0）

> 基线：2026-12-19，分支 `pending`，版本 `3.23.0+32`（待发布；未合并 main、未发布）。
> 本轮实现的是**朗读引擎 / 设置 / 自动朗读 / 试听 / 离线模型管理 / 默写与听写输入**。

## 1 引擎选择

| 引擎 | 依赖 | 默认 | 行为与边界 |
|---|---|---|---|
| 系统语音 | `flutter_tts 4.2.5` | 是 | 调用设备 TTS，零包体、可离线（取决于系统音色）；中文音色和离线属性因设备而异 |
| Azure 在线 | `flutter_azure_tts 1.0.0`（本地补丁） | 否 | Azure Speech 神经语音；用户自带 Key/Region；Key 存 `flutter_secure_storage`；按 Azure 字符计费；默认语速 1.0 时 SSML 省略 `<prosody>`，每次约省 30 个计费字符 |
| Kokoro 离线 | `sherpa_onnx 2.0.4` + 模型 | 否 | 本地 Kokoro v1.1-zh int8（中文 + 英文，103 音色）；模型不随 APK 打包，必须由用户触发下载/导入 |

- 默认**关闭朗读**；首次使用需在「设置 → 朗读与听写」打开总开关。
- 云端引擎必须额外打开「我了解文本会发送到 Microsoft」确认；切换引擎时还会弹一次确认框。
- 离线 Kokoro 在独立 isolate 中加载模型和推理；首次合成需等待模型加载（超时 120s），后续复用 worker。
- 朗读前会去掉 HTML、LaTeX、代码块、URL 和 `media:` 引用；填空未揭示时把目标空读作「空白」，揭示后读完整文本；选择题未作答读题干，作答后读正确选项。

## 2 设置项（`app_settings`，不改 schema）

`tts_enabled`、`tts_engine`、`tts_auto_read_front`、`tts_auto_read_back`、`tts_rate`、`tts_locale`、
`tts_system_voice`、`tts_azure_region`、`tts_azure_voice`、`tts_sherpa_speaker_id`、
`tts_mirror_url`、`tts_cloud_consent`、`review_input_mode`（全局默认）。Azure Key 不在其中，单独存安全存储。

> Edge 在线引擎已移除：不再依赖 `flutter_edge_tts`，旧 `tts_engine=edge` 设置会回退到系统语音；历史复核与决策见 [`docs/LGPL合规复核.md`](LGPL合规复核.md)。

语音播放与现有卡片音频共用 `AudioPlayback` 单例：TTS 开始会抢占卡片音频，卡片音频开始会以 evicted 回调停止 TTS；离开复习页或页面销毁时停止朗读。

## 2.1 默写 / 听写模式

- 入口：复习页和混合复习页底部快速切换胶囊「全局 / 普通 / 默写 / 听写」；「设置 → 朗读与听写」设全局默认，「学习参数」可按科目覆盖。全局存 `app_settings.review_input_mode`（`normal` / `dictation` / `listening`，默认普通）；科目覆盖存 `decks.config_json.review_input_mode`（省略/非法 = 跟随全局，`DeckConfig` schema 仍为 3）。
- 快速切换：单科复习页写当前科目覆盖；混合复习页写当前卡所属科目覆盖；点「全局」清除覆盖。已下载/输入的当前卡状态会重置，模式切换不写复习日志。
- **默写**：显示题面，输入答案后点「核对答案」；**听写**：不显示题面，进入卡片时自动播放语音（需先启用朗读），可「重播」或「慢速」（当前语速 × 0.7，下限 0.5×）。未启用朗读时听写选项不可选；已选听写后又在设置里关闭朗读，卡片内会提示并可跳到朗读设置。
- 卡片映射（确定性规则）：
  - 正反面：题面 = 正面，答案 = 反面；听写朗读反面。
  - 填空：题面 = 隐藏目标空的原文，答案 = 目标空；听写朗读完整原文。
  - 选择：题面 = 题干（不展示选项），答案 = 正确选项；听写朗读正确选项。
  - 自定义：仅支持纯文本字段；答案 = 最后一个非空文本字段，其余文本字段作为题面；听写朗读该答案字段。含图片/音频字段时退回普通模式。
- 答案比对：去 HTML、Unicode NFKC、转小写、合并空白，并去掉常见中英文句读（`，,。；;：:！!？?、`）；数字中的小数点会先保护，`3.14` 不会和 `314` 误判为相同。
- 核对结果只用于提示（正确时高亮「良好」、错误时高亮「重来」），**不会自动写复习日志**；最后仍由用户在四档里评分。
- 没有文字答案的卡（空答案、无选项选择题、含图片/音频的自定义卡等）会退回普通模式，并在卡片上提示；单题输入内容只存在内存，切卡、切模式、评分后清空，不落盘、不进备份/同步。

## 2.2 设置页反馈与缓存（2026-12-19 补充）

- Azure 设置区新增「保存并测试连接」：先保存当前 Region/Key（Key 仍只进安全存储），再读取 Azure 音色；成功提示「Azure 连接成功，读到 N 个音色」，失败显示可读错误。
- Kokoro 模型下载在有进度时显示「下载中 N%」，下载/导入/删除失败统一用红色错误文字（不再靠错误文本是否包含「失败」判断）；「试听当前引擎」执行期间禁用，避免连点抢占播放。
- 模型下载支持**取消**（保留 `.download.part` 部分文件，按钮改为「继续下载模型」）、**断点续传**（HTTP Range；服务端不支持 Range 时自动从头下载）与**空间预检**（约需 400MB，空间不足时在发请求前报错）。取消不是失败，不显示红色错误；下载/校验/删除失败仍保留现有错误处理。
- 合成音频缓存上限 64 MB，每次写入后从最旧文件开始裁剪，刚写入的当前音频不删；仍可在设置页手动「清除朗读缓存」。缓存不进入备份/同步，也不含 Key。
- Edge 在线引擎已移除，不再有 Edge 试听/live 测试；其余测试不依赖外网。
- 人工听辨不在自动测试内，统一见 [`docs/发布前验证与人工听辨清单.md`](发布前验证与人工听辨清单.md) §3。

## 3 Kokoro 离线模型

- 模型：`kokoro-int8-multi-lang-v1_1`（Kokoro v1.1-zh，中文 + 英文，103 音色，Apache-2.0）。
- 官方包：`kokoro-int8-multi-lang-v1_1.tar.bz2`，大小 **147,052,523 字节**，解压约 215MB（建议预留约 400MB 空间）。
- 固定 SHA-256：`259c9c8bc906d6078e4e0570421885dabb68b539c2f970fcbb890a58eeaf3e9c`。
- 官方源：<https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2>。
- 内置镜像（按顺序优先，均返回同一份官方包）：
  - <https://gh-proxy.com/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2>
  - <https://ghproxy.net/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2>
  - <https://gh-proxy.org/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2>
- 安装目录：`<app support>/tts/models/kokoro-int8-multi-lang-v1_1/`；临时目录在同级 `tts/tmp/`。
- 三种安装方式（都只在用户操作时发生）：
  1. 设置页点「下载模型」，按「自定义镜像 → 内置镜像 → 官方源」顺序流式下载并校验大小与 SHA-256；
  2. 填可选自定义镜像 URL（必须 https），它排在内置镜像之前；所有候选都必须通过固定 SHA-256；
  3. 用户先自行下载官方 `.tar.bz2`，在设置页点「导入模型包」选择文件；同样强制校验大小与 SHA-256。
- 完成后解压到临时目录，校验模型/voices/tokens/词典/espeak-ng-data 齐全后，先在正式目录同级组装 staging，再用 backup 完成替换；失败或进程中断时旧模型保留，下次安装前恢复 backup 并清理残留 staging。
- 中国网络不把境外站点直连视为可靠路径：内置镜像先行，官方 GitHub 只做最后回退；镜像属于第三方传输通道，不发送用户文本/凭据，字节内容由固定 SHA-256 约束。
- **不会**在 App 启动、进入设置页或切换引擎时自动下载。删除模型只删本机模型目录和临时目录。
- 部署取舍：把 147MB 压缩包内置进 APK 会让基础包从约 92.3MB 增到约 244MB，且首次使用仍需释放约 215MB；"按需加载"只省运行时内存，不省安装包/更新流量。因此基础包保持镜像优先下载 + 本地导入；如确需彻底离线安装，应另做带模型的离线版/渠道包，而不是默认增大所有用户包。

## 4 与 flutter_onnxruntime 的 ONNX Runtime 冲突（构建期处理）

`flutter_onnxruntime 1.10.0` 的 `onnxruntime-android` 为 **1.28.0**；`sherpa_onnx 2.0.4` 的 `libonnxruntime.so` 为 **1.28.2**。两者都带 `libonnxruntime.so` 且符号版本不同，不能简单合并：

- `libonnxruntime4j_jni.so` 需要 `OrtGetApiBase@VERS_1.28.0`；
- `libsherpa-onnx-c-api.so` 需要 `OrtGetApiBase@VERS_1.28.2`。

因此 `android/app/build.gradle.kts` 在构建期做：

1. 从 `onnxruntime-android` AAR 取 `jni/arm64-v8a/libonnxruntime.so`（1.28.0）；
2. 复制 `sherpa_onnx_android_arm64` 的 `libsherpa-onnx-c-api.so`，把 `.gnu.version_r` 中该 ORT 版本需求的名称 **VERS_1.28.2 → VERS_1.28.0**，并同步重写 `Vernaux.vna_hash`；
3. 把生成物放到 `build/app/patched-sherpa-jni/arm64-v8a/` 并通过 `sourceSets.main.jniLibs.srcDir` 参与打包；
4. 用 `packaging.jniLibs.pickFirsts` 吃掉各 ABI 的重复 `libonnxruntime.so` 冲突，最终只产出 arm64-v8a。

**维护注意**：升级 `flutter_onnxruntime` 或 `sherpa_onnx` 后必须重新验证这个补丁；任务会检查版本字符串长度，长度不一致会直接失败。若上游改成同一 ORT 版本，应删除该补丁和 `onnxRuntimeAar` 配置。真机验证：App 启动（`flutter_onnxruntime` 插件注册不崩溃）和 Kokoro 合成均已走通；未实际跑 AI 向量推理（见下）。

## 5 测试与验证（2026-12-19）

- `flutter analyze --no-pub` → No issues。
- `flutter test --no-pub` → **831 通过 / 4 跳过**（2026-12-20 v3.24 加固后；4 个 live 用例默认跳过：真实 WebDAV / GitHub / Gitee / 主数据同步；live 用例已另用临时仓库/WebDAV 实测通过）；TTS 相关新增 45 条；模型下载取消/续传/空间预检 3 条 + 继续下载文案 1 条 + 完整 `.part` 直接安装/校验失败重下 2 条；旧 `tts_engine=edge` 回退 1 条；另有依赖/构建 2 条、Bug 回归 4 条、刷题布局 1 条、Markdown 5 条、模拟考 3 条、备份提醒 3 条。LGPL 专项测试已随 Edge 移除删除。
- 本地 release 构建（2026-12-19 晚，发布收口 + Kokoro 修复 + AI 显示修正）：`flutter build apk --release --no-pub` 成功，APK **92.3MB / 96,828,487 字节**（SHA-256 `f327a7c8…`），版本 `3.23.0+32`，正式 release 签名 `25b3dbfc…`，只含 arm64-v8a；`aapt2` 核对 `allowBackup=false`、`INTERNET`、`POST_NOTIFICATIONS`；APK 内已无 `LICENSES/` assets；构建已启用 AGP Built-in Kotlin，不再输出 KGP 警告。
- Azure SSML 计费优化（2026-12-20，v3.24）：`third_party/flutter_azure_tts` 本地补丁在默认语速 1.0 时省略 `<prosody>`；`test/azure_tts_ssml_test.dart` 断言默认语速不含 prosody、非 1.0 仍保留；手机真机默认语速 Azure 合成成功生成 25,920 字节 MP3（`tts_cache`）。
- Azure 变速真机（2026-12-20，v3.24）：vivo V2148A 将语速调到 1.5× 后点「试听当前引擎」，Azure 真实合成生成 **22,464 字节** MP3（默认 1.0× 为 25,920 字节），无 `TtsException` / `E/flutter`；测试后语速已恢复 1.0×。
- Kokoro 模型安装原子化（2026-12-20，v3.24）：同目录 staging + backup 替换与中断恢复；`test/sherpa_model_manager_test.dart` 新增 2 条（内容不完整的新包保留旧模型、backup/staging 遗留现场恢复旧模型）。
- Kokoro 修复：真机反馈「模型下载完成后导入前闪退」。根因是 bzip2 解压 147MB→约 215MB 在 UI isolate 执行导致 ANR；改为 `Isolate.run` 后台解压、清理残留 `extract_*` 目录、完整 `.part` 校验通过后直接安装。vivo 真机重新安装修复包后模型安装成功、中文/英文试听生成 WAV（79,372 / 76,268 字节）、无崩溃。
- vivo V2148A（Android 13）实测：
  - 最终包同签名覆盖安装，启动进入总览，无崩溃；
  - 系统引擎试听按钮点击后无错误提示；
  - 手动放置 Kokoro 模型后选择离线引擎并点试听，成功生成 79,376 字节 WAV 缓存（模型加载/合成未崩溃）；
  - 测试后已删除手动放置的模型、缓存和测试 APK，并把设置恢复为「未启用 / 系统语音」。
- 真机 UI 冒烟：`flutter test integration_test/dictation_ui_test.dart -d <deviceId>` 在 vivo V2148A 通过（底部快速切换「默写」胶囊 → 输入答案 → 核对正确 → 出现四档评分）；该用例使用内存库，不触碰设备用户数据。
- 真机真实下载：`flutter test integration_test/model_download_live_test.dart -d <deviceId>` 在 vivo V2148A 通过；首次仅尝试官方源时 60 秒超时，改为内置镜像优先后下载进度 1%→100%，校验并通过 SHA-256 后安装，模型目录合计 **215,227,172 字节**（含构建/安装共 3 分 32 秒）。

## 6 未验证 / 后续

- Azure 真实合成已由用户用真实 Key 验证通过（2026-12-19）；v3.24 手机端默认语速 1.0× 与 1.5× 真机合成均已验证；「保存并测试连接」已实现并通过组件单测。Edge 在线引擎已移除。
- 模型下载已在真机集成测试中走完按钮/进度/成功文案/安装状态与 SHA-256；模型导入的 `FilePicker` UI 仍未在真机走；官方源直连不作为可靠路径。
- 用户已人工听辨系统语音、Azure、Kokoro 中文/英文、复习自动朗读与听写（Azure）通过；人工听辨步骤见 [`docs/发布前验证与人工听辨清单.md`](发布前验证与人工听辨清单.md) §3；华为平板已安装 3.23.0+32 并冷启动通过。
- 默写/听写已实现并通过主机单测/组件测试及真机单页冒烟；尚未做完整真机 UI 走查（输入法、窄屏键盘遮挡、混合复习页）与人工听辨。
- 仅默认关闭朗读；自动朗读需用户打开总开关及对应自动朗读开关。
- **LGPL**：Edge 在线引擎已整体移除，应用不再包含 LGPL/AGPL 依赖；决策与历史复核见 [`docs/LGPL合规复核.md`](LGPL合规复核.md)。
