# TTS 朗读与模型下载（v3.24 pending）

> 基线：2026-12-19，分支 `pending`，版本仍为 `3.22.0+31`（未合并 main、未发布）。
> 本轮实现的是**朗读引擎 / 设置 / 自动朗读 / 试听 / 离线模型管理 / 默写与听写输入**。

## 1 引擎选择

| 引擎 | 依赖 | 默认 | 行为与边界 |
|---|---|---|---|
| 系统语音 | `flutter_tts 4.2.5` | 是 | 调用设备 TTS，零包体、可离线（取决于系统音色）；中文音色和离线属性因设备而异 |
| Edge 在线 | `flutter_edge_tts 0.0.3` | 否 | 微软 Edge 朗读端点；免 Key；必须用户确认后联网；非官方公开 API，稳定性受上游影响；包内含 LGPL-3.0 片段 |
| Azure 在线 | `flutter_azure_tts 1.0.0` | 否 | Azure Speech 神经语音；用户自带 Key/Region；Key 存 `flutter_secure_storage`；按 Azure 字符计费 |
| Kokoro 离线 | `sherpa_onnx 2.0.4` + 模型 | 否 | 本地 Kokoro v1.1-zh int8（中文 + 英文，103 音色）；模型不随 APK 打包，必须由用户触发下载/导入 |

- 默认**关闭朗读**；首次使用需在「设置 → 朗读与听写」打开总开关。
- 云端引擎必须额外打开「我了解文本会发送到 Microsoft」确认；切换引擎时还会弹一次确认框。
- 离线 Kokoro 在独立 isolate 中加载模型和推理；首次合成需等待模型加载（超时 120s），后续复用 worker。
- 朗读前会去掉 HTML、LaTeX、代码块、URL 和 `media:` 引用；填空未揭示时把目标空读作「空白」，揭示后读完整文本；选择题未作答读题干，作答后读正确选项。

## 2 设置项（`app_settings`，不改 schema）

`tts_enabled`、`tts_engine`、`tts_auto_read_front`、`tts_auto_read_back`、`tts_rate`、`tts_locale`、
`tts_system_voice`、`tts_edge_voice`、`tts_azure_region`、`tts_azure_voice`、`tts_sherpa_speaker_id`、
`tts_mirror_url`、`tts_cloud_consent`、`review_input_mode`（全局默认）。Azure Key 不在其中，单独存安全存储。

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
- 完成后解压到临时目录，校验模型/voices/tokens/词典/espeak-ng-data 齐全后再替换正式目录；失败不改动已有模型。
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
- `flutter test --no-pub` → **796 通过 / 4 跳过**（4 个 live 同步测试仍跳过）；TTS 相关新增 39 条：上一轮 22 条（文本提取 5、缓存/WAV 3、设置持久化 3、模型管理器 5、设置页 4、服务门控 1、复习页自动朗读 1），默写/听写 12 条（卡片映射与答案比对 7、复习页/混合复习页组件 4、设置页 1），镜像优先/回退 2 条，按科目覆盖与快速切换 3 条；另有依赖/构建测试 2 条。
- 本地 release 构建：`flutter build apk --release --no-pub` 成功，APK **92.3MB / 96,812,277 字节**，版本仍为 `3.22.0+31`，正式 release 签名；构建已启用 AGP Built-in Kotlin，不再输出 KGP 警告（`third_party/` 补丁说明见 `third_party/README.md`）。
- vivo V2148A（Android 13）实测：
  - 最终包同签名覆盖安装，启动进入总览，无崩溃；
  - 系统引擎试听按钮点击后无错误提示；
  - 手动放置 Kokoro 模型后选择离线引擎并点试听，成功生成 79,376 字节 WAV 缓存（模型加载/合成未崩溃）；
  - 测试后已删除手动放置的模型、缓存和测试 APK，并把设置恢复为「未启用 / 系统语音」。
- 真机 UI 冒烟：`flutter test integration_test/dictation_ui_test.dart -d <deviceId>` 在 vivo V2148A 通过（底部快速切换「默写」胶囊 → 输入答案 → 核对正确 → 出现四档评分）；该用例使用内存库，不触碰设备用户数据。
- 真机真实下载：`flutter test integration_test/model_download_live_test.dart -d <deviceId>` 在 vivo V2148A 通过；首次仅尝试官方源时 60 秒超时，改为内置镜像优先后下载进度 1%→100%，校验并通过 SHA-256 后安装，模型目录合计 **215,227,172 字节**（含构建/安装共 3 分 32 秒）。

## 6 未验证 / 后续

- Edge 在线合成未实测（只在测试中验证了开关与设置路径）；Azure 未实测（无 Key）。
- 模型下载已在真机集成测试中走完按钮/进度/成功文案/安装状态与 SHA-256；模型导入的 `FilePicker` UI 仍未在真机走；官方源直连不作为可靠路径。
- 仅验证了合成和播放调用链，未做人工听辨音质；华为平板未连接未测。
- 默写/听写已实现并通过主机单测/组件测试及真机单页冒烟；尚未做完整真机 UI 走查（输入法、窄屏键盘遮挡、混合复习页）与人工听辨。
- 仅默认关闭朗读；自动朗读需用户打开总开关及对应自动朗读开关。
