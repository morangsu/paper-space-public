# 更新记录

## 3.27.0 — 2027-01-01

**连续复习自动续批（2027-01-01）**

- 单科与混合复习评完当前一批最后一张后，若今日额度还能取出下一批，直接留在当前复习页继续，不再每批跳到结算页；进度条下方短暂提示「本轮完成，已继续下一批」。
- 没有下一批（额度用完或无到期/新卡）、主动点「停止复习」或请求没有可续卡时，仍进入原结算页，保留「再学几张新卡」等入口。
- 每批仍作为独立 `review_sessions` 会话记录，每日额度、预留、租约、断点恢复沿用现有逻辑；续批时重置进度偏移、卡型筛选与上一批撤销窗口；单科与混合页行为一致。
- 新增回归：`test/review_continue_batch_test.dart`（单科多批续上、单批直接结算、混合多批续上），并更新 `test/review_continue_auto_sync_test.dart` 覆盖开启启动自动同步时的自动续批。

**复习结算后继续复习评分无效修复（2027-01-01）**

- 修复开启「启动后自动同步一次」时，从复习结算页（`/session`）等壳外路由返回主壳会重建 `SyncBootstrap` 并再次执行启动同步；自动同步合并会以 `forceAll` 关闭进行中的复习会话，导致点「继续复习」后新开的会话被关闭、评分被拒绝或看似无反应。启动自动同步（主数据与刷题）改为本次 App 运行只执行一次。
- 启动自动同步在合并前检测到进行中的复习会话时跳过本次合并，不再关闭会话或覆盖进度；手动同步/恢复保持原有先关闭会话的行为。
- 新增回归：`test/review_continue_auto_sync_test.dart`（结算页继续复习后评分落库）、`test/sync_bootstrap_test.dart`（有进行中会话时仅进度/完整同步均跳过合并）、`test/practice_sync_bootstrap_test.dart`（主壳重建不重复执行启动刷题同步）。

**学习参数编辑页科目切换（2026-12-24）**

- 设置 → 学习参数 → 编辑参数页顶部新增科目选择器，可在当前页快速切换父科目/子科目，保存只写入所选科目，不改变当前复习科目；有未保存修改时切换会先确认。
- 编辑参数页「保存」按钮移至页面右上角。
- 编辑参数页补充「单次会话上限」说明：一轮复习最多取多少张卡，优先到期旧卡，剩余名额再取新卡；不是每日总量上限。
- 版本升至 `3.27.0+37`。

## 3.26.0 — 2026-12-24

**刷题 AI 快速回答（2026-12-24）**

- 练习页右上角新增「AI 快速回答」：可拖动、可调整大小的悬浮窗默认停在内容区右上角，显示参考答案与解析；只展示，不自动填入、不写入作答统计。
- AI 回答本地缓存跨重启保留：按题目内容、模型、服务地址、推理强度与提示词版本失效，最多保留 500 条；不进入刷题同步与备份，支持重新生成。
- 「复制本题」放入页面顶部操作区：按当前选项显示顺序复制题干与选项纯文本，不含答案、解析与图片；判断题无选项时补“正确/错误”。
- 代码审计修复：随机选项下 AI 答案字母映射到当前显示顺序；删除题库/恢复备份清理缓存；限制单条回答长度；缓存单条增量合并防覆盖；文件缓存原子写入；补充异步加载 mounted 检查与调整大小语义标签。
- 版本升至 `3.26.0+36`。

## 3.25.0 — 2026-12-24

**刷题交互、AI 判分选择与主观题错题本，以及刷题稳定性修复（2026-12-24）**

- 导入页新增目标科目选择器：默认当前科目，可切换任意科目（含子科目）；切换后清空预览并按所选科目重新去重，导入后不强制切换当前科目。
- 刷题首页新增题型多选（单选/多选/判断/填空/主观），开始练习前可勾选本轮使用 AI 判分的主观题/填空题；主观题默认开启、填空题默认关闭，做题时仍可逐题切换。
- 练习页 AI 判分开关移至右上角操作区；答题卡中答错的题（客观错题、主观/AI 低分题）用红框标示。
- 题库页“开始练习”不再每次弹出 AI 判分选择；改为题库右上角 AI 图标按钮预先选择并保存，开始练习直接按已选设置进入（未设置时按默认：主观题开、填空题关）。
- 主观题 AI 判分在 AI 配置未就绪时区分“缺 Key / 未启用云端 AI / 配置不完整”，提供直达设置入口；保存 API Key 时若未启用云端 AI 会询问是否启用；做题过程中补齐配置后可立即判分，无需重新进入练习。
- 主观题与启用 AI 判分的填空题得分率低于 60% 进入主观/AI 错题本；提分后只显示移出建议，不自动移出；错题页支持手动移出、一键移出全部达标题目及多选移出。
- 答题卡可切回已答题只读回看（答案/判分/反馈），不重复计分；单题作答快照随断点保存并兼容旧断点；重复开始已有断点的题库会询问继续上次或重新开始。
- 统计与错题 CSV 增加主观/AI 错题列，AI 判分填空题计入得分率，不计入客观错误率；备份/同步中的统计 JSON 新增字段向后兼容。
- README、题库格式、刷题题库格式、导入说明与同步说明同步更新。
- 修复刷题过程中切换横竖屏导致进度丧失：`ShelledPage` / `AppNavChrome` 改为持有稳定 `GlobalKey` 的 StatefulWidget，跨手机底栏/图标轨/侧栏布局切换时保留页面 State（新增回归测试）。
- 修复筛选题型开始练习后退出，题库页/首页错题统计不及时刷新的问题：客观题作答、AI 判分、手动评分及清空练习断点时立即失效 `practiceDataProvider`，不再依赖返回题库后的回调（新增回归测试）。
- 版本升至 `3.25.0+35`。

## 3.24.1 — 2026-12-20

**Bug 与安全修复（2026-12-20，v3.24.1）**

- 修复 `MediaStore` 路径穿越：`media:../...` 不再能读取/删除/写入 `media/` 目录外的文件；新增回归测试。
- 修复练习打印版 HTML 图片注入：仅接受 png/jpeg/gif/webp 的 base64 data URL 并转义输出；导入侧同步收紧；新增回归测试。
- 备份导出排除 WebDAV 地址/账号与 AI 自定义 Base URL；恢复过程跳过全部 `backupExcludedSettingKeys`（含旧备份中的密码/设备身份/同步配置）；新增回归测试。
- AI Base URL 强制 HTTPS（仅本机回环允许 http，拒绝 userinfo），客户端与设置页双校验；新增测试。
- Azure Region 只允许字母/数字/连字符；SSML 文本做 XML 转义；新增测试。
- 练习 CSV 导出中和 `= + - @` 公式注入；新增测试。
- WebDAV/AI 回环判定修正 `127.*` 前缀绕过，改为严格 IPv4 回环判断。
- Android manifest 移除未使用的 `RECORD_AUDIO`、`WRITE_EXTERNAL_STORAGE`、`READ_EXTERNAL_STORAGE` 权限（由 camera_android_camerax 带入）；`aapt2` 已验证。
- `NativeTextField` 的平台通道调用统一捕获 `MissingPluginException`/`PlatformException`，避免 view 销毁竞态产生未处理异步异常。
- 版本升至 `3.24.1+34`。
- 验证：`flutter analyze --no-pub` No issues；`dart analyze --fatal-infos lib test` No issues；`flutter test --no-pub --coverage` **839 通过 / 4 跳过**；覆盖率 **66.3%**；候选 release 构建通过（96,893,915 字节，SHA-256 `111e1b59ca5256b2ae9e816208d80b16888886f411a22b925f5f5b401c2a4856`，`3.24.1` / `34`，正式签名，arm64-v8a）。
- CI：run `50596654317`（head `7a58f3e`）`analyze-and-test` success（build-release-apk 按 push 事件跳过）。
- 正式发布：PR #11 已合并 `main`（merge commit `f3dce3f`），tag `v3.24.1`，GitHub Release <https://github.com/morangsu/paper-space-public/releases/tag/v3.24.1>，附件 `paper-space-3.24.1.apk` 与 `.sha256`。
- 发布 CI：PR run `50597738779`（`analyze-and-test` + `build-release-apk`）均 success；main run `50599000083` `analyze-and-test` success、`guard-main` run `50599000045` success。
- 发布真机冒烟：vivo V2148A 与华为 DBY-W09 覆盖安装 `3.24.1+34` 成功；冷启动 `Status: ok` / `LaunchState: COLD`（587 ms / 315 ms），无 FATAL / E/flutter。
- 详细记录见 [`docs/Bug与安全检查-v3.24.md`](docs/Bug与安全检查-v3.24.md)。

## 3.24.0 — 2026-12-20

**手写笔输入（v3.24 开发中，2026-12-20）**

- 新增 `NativeTextField`：Android release 中普通文本输入框改用原生 `EditText` PlatformView，支持华为全局手写（直接写在输入框内显示笔迹并转文字）；通过 `paper_space/native_text_field` 通道同步文本、选区、焦点和提交事件。
- 密码/密钥（`native: false`）、数字键盘、只读、禁用、带 `inputFormatters` 的字段保留 Flutter `TextField`；主机测试、iOS 和 debug 构建回退 Flutter。
- 卡库搜索、卡片编辑、刷题主观题/填空、同步地址/账号、AI 输入等普通文本字段已替换；Flutter 侧用 `InputDecorator` 保留边框/label/prefix/suffix/helper/error。
- 验证：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **821 通过 / 4 跳过**；华为 DBY-W09 原生 EditText 真实 M-Pencil 有笔迹有文字，`NativeTextField` 搜索框/卡片正面模拟手写出现笔迹与文字「一」。详见 `docs/手写笔输入.md`。
- CI：workflow_dispatch run `50582274866`（head `4cec608`）`analyze-and-test` / `build-release-apk` 均 success；pending 构建 96,893,951 字节，SHA-256 `7ee0c176…`。

**Azure TTS 计费优化（v3.24，2026-12-20）**

- `third_party/flutter_azure_tts` 本地补丁：默认语速 1.0 时 SSML 省略 `<prosody>`（Azure 只对 `<speak>`/`<voice>` 免计费，每次约省 30 个计费字符）；非 1.0 语速仍保留 `<prosody rate='...'>`。
- 新增 `test/azure_tts_ssml_test.dart` 2 条断言；全量 `flutter analyze --no-pub` No issues，`flutter test --no-pub` **823 通过 / 4 跳过**。
- 真机验证：vivo V2148A 默认语速 Azure 合成成功生成 25,920 字节 MP3；1.5× 等非默认语速由 SSML 单测覆盖。
- 文档：`docs/v3.24-待办.md` 标记完成，`docs/TTS朗读与模型下载.md`、`third_party/README.md`、`THIRD_PARTY_NOTICES.md` 同步说明。
- CI：workflow_dispatch run `50585076317`（head `d01a940`）`analyze-and-test` / `build-release-apk` 均 success。

**成熟度加固（v3.24，2026-12-20）**

- 同步安全：WebDAV 只接受 HTTPS 地址（本机回环地址仅用于测试）；Provider 对每个请求（包括 PROPFIND 返回的 href）校验协议和同源，拒绝明文 HTTP 与跨站地址；主同步/刷题同步保存配置时前后端双重拒绝非本机 HTTP。
- Gitee Token 只走 `Authorization: Bearer` 请求头，不再出现在 URL 查询参数或请求体；Gitee live 测试清理请求同步改为请求头。
- KDF 参数上限收紧为当前生产参数（Argon2id 64 MiB / 3 次 / 4 并行，PBKDF2 210000 次），拒绝远端参数放大；新增边界回归测试。
- Kokoro 模型安装改为同目录 staging + backup 替换：解压、校验或替换失败保留旧模型；下次安装/下载前恢复中断的 backup 并清理残留 staging。新增 2 条回归测试。
- CI 增加 `flutter test --coverage` 与 `tool/check_coverage.py` 门禁（`lib/**` 剔除生成代码 ≥65%）；本地 `flutter analyze --no-pub` No issues、**831 通过 / 4 跳过**，行覆盖率 **66.3%**。
- 版本升至 `3.24.0+33`；PR #9 已合并 `main`（merge commit `8bd0cf6`），tag `v3.24.0`，GitHub Release <https://github.com/morangsu/paper-space-public/releases/tag/v3.24.0>，附件 `paper-space-3.24.0.apk` 与 `.sha256`。
- 本地 release APK：**96,894,023 字节**，SHA-256 `e5cbef988e20f5c1a54539f1f63e7e6e00dce50872916867553934e65dec62ae`，`3.24.0` / `33`，正式签名 `25b3dbfc…`，arm64-v8a；vivo V2148A 与华为 DBY-W09 覆盖安装成功，冷启动 `Status: ok`、`LaunchState: COLD`（手机 660 ms / 平板 309 ms），无 FATAL / E/flutter。
- 真机复核：卡库搜索在手机/平板均为原生 `android.widget.EditText`；手机输入测试串过滤为空状态；平板 adb 文本注入未进入该字段（系统 IME served view 非该 EditText，需真实手写笔/手动键盘复测）；vivo Azure 1.5× 真机合成生成 22,464 字节 MP3（默认 1.0× 为 25,920 字节），测试后语速已恢复 1.0×。
- 测试：`flutter analyze --no-pub` No issues；`flutter test --no-pub --coverage` **831 通过 / 4 跳过**；覆盖率 **66.3%**；CI run `50590376368`（head `d82ece7`）`analyze-and-test` / `build-release-apk` 均 success。
- 发布 CI：PR run `50592139338`（head `3e58d58`）`analyze-and-test` / `build-release-apk` 均 success；合并后 main run `50593384684` `analyze-and-test` success、`guard-main`（run `50593384632`）success。

## 3.23.0 — 2026-12-20

**发布收口与 3.23.0 候选包**

- 版本升至 `3.23.0+32`；`flutter analyze --no-pub` No issues；`flutter test --no-pub` **820 通过 / 4 跳过**。
- 正式 release APK **96,828,415 字节 / 92.3MB**，SHA-256 `b624d38253cba4033a81591a76145513c1a74924d8941a0ba84b06da75e26b06`，`3.23.0` / `32`，正式签名 `25b3dbfc…`，arm64-v8a；APK Signature Scheme v2 验证通过；`allowBackup=false`，含 `INTERNET`、`POST_NOTIFICATIONS`；APK 内无 `assets/flutter_assets/LICENSES/` assets。
- 正式发布：tag `v3.23.0`（指向 `d6eba27`），GitHub Release <https://github.com/morangsu/paper-space-public/releases/tag/v3.23.0>，附件 `paper-space-3.23.0.apk` 与 `.sha256`。
- vivo V2148A：备份到 `build/backup_phone_v323_20261219/data.tar`（159,744 字节）后以 root 执行 `pm install -r --skip-verification` 覆盖安装成功；冷启动 `TotalTime: 487 ms`；SQLite `integrity_check=ok`、`user_version=8`，数据保留（测试机为空库）。
- 升级路径：vivo 上从已发布正式包 v3.22.0（`versionCode=31`）覆盖安装到 3.23.0+32 成功；旧包冷启动 671 ms，新包覆盖后冷启动 594 ms，测试机为空库。
- **Kokoro 模型安装闪退修复**：用户真机测试反馈「模型下载完成后导入前闪退」。根因是 `archive` 的 bzip2 解压 147MB→约 215MB 在 UI isolate 执行，阻塞主线程触发 ANR；同时 `.download.part` 已完整时仍会删除重下。修复：解压移到 `Isolate.run` 后台 isolate，启动时清理上次残留的 `extract_*` 目录，完整且 SHA-256 通过的 `.part` 直接安装。新增 2 条回归测试（完整 .part 直接安装、校验失败重新下载）；vivo 真机重新安装修复包后模型安装成功、中文/英文试听生成 WAV、无崩溃。
- **设置·AI 的 OCR 状态修正**：本地模型卡片里 `PP-OCRv6_small` 仍显示「v3 开放」和禁用图标，实际 OCR 已在 v3.4 提供；改为「已就绪」+ 成功图标，并补「本地 OCR 已启用（PP-OCRv6 small int8，不联网）」说明。新增 1 条组件回归测试。
- 4 个 live 同步测试已用临时私有仓库/WebDAV 实测通过：GitHub `morangsu/paper-space-sync-live-20261219`、Gitee `morangsu/paper-space-sync-live-20261219`（测试包已清理，仓库待用户删除）、坚果云 WebDAV 单端与三端（测试文件已清理，空目录因服务端拒绝 DELETE 保留）。
- 用户人工听辨：系统语音、Azure、复习自动朗读（Azure）、听写（Azure）通过；Kokoro 中文/英文原为「下载后闪退」，修复后真机安装与合成通过，音质听辨待用户确认。
- 华为 DBY-W09（Android 12）：备份到 `build/backup_tablet_v323_20261219/data.tar`（2,194,944 字节）后 root 覆盖安装 3.23.0+32 成功；冷启动 `TotalTime: 347 ms`；SQLite `integrity_check=ok`、`user_version=8`。
- Argon2id 真机计时：华为 DBY-W09 生产参数（64 MiB / 3 次 / 4 并行）封包 **4458 ms** / 解封 **3533 ms**（1000 字节 JSON 载荷）；临时 integration_test 已删除，`pubspec.lock` 已还原。
- App 层双机同步（WebDAV，vivo + 华为）：手机保存本机包 35,484 KB；平板合并新增 1024 篇笔记/1024 张卡；手机复习 1 张卡后冷启动自动同步，平板冷启动自动同步合并到 1 条复习日志（reps=1），双方均上传包。平板启动日志出现一次 `SyncIoException`，但数据已合并并上传；测试包已删除，设备已恢复「同步文件」并关闭自动同步。
- 旧版互通：尝试 v3.22.0（PBKDF2）与新版包互通未完成（旧版启动自动同步报 `SyncIoException`，UI 自动化无法触发手动合并）；按用户指示放弃旧版互通，不再作为发布门槛。
- 新增 `docs/v3.24-待办.md`：记录 Azure TTS 默认语速省略 `<prosody>` 的计费优化（每次约省 30 个计费字符），留待 v3.24 解冻后处理。
- 待用户执行：人工听辨、Azure 真实 Key 实测、Argon2id 真机耗时/旧版互通、双机真实云端自动同步等，见 `docs/发布前验证与人工听辨清单.md`。
- CI：PR #7（run `50508311804`）`analyze-and-test`、`build-release-apk` 均 success；合并后 main CI（run `50509927200`）`analyze-and-test` success，`guard-main`（run `50509927220`）success；此前 AI 显示修正 run `50502908317` 两个 job 也 success。

**体验补全与设计冻结（2026-12-19 晚）**

- Markdown / Obsidian 导入：`.md`/`.markdown` 支持单行 `问题::答案` 与 `Q:/A:`、`问题：/答案：` 块；忽略 frontmatter/标题/code fence/`#flashcard` 标签；媒体/空答案跳过并报告。说明见 `docs/Markdown导入说明.md`。
- 同步页新增版本兼容提醒卡：当前 App 版本、Argon2id 信封 v3、两端需同版本、schema 3 旧版回退默认、旧 PBKDF2 包仍可读取。
- Kokoro 模型下载：取消（保留 `.part`，按钮改「继续下载模型」）、HTTP Range 断点续传（服务端不支持则从头）、约 400MB 空间预检；取消不算错误。
- 模拟考结果：成绩页/记录详情新增「重练本次错题」；题库页最近记录可点开逐题详情；新增当前题库模拟考记录 CSV 导出；刷题会话支持指定 `questionIds`。
- 数据安全：记录 `last_backup_at`；总览在有卡片且从未备份或超过 14 天时显示备份提醒，可一键进入数据页导出。
- **设计冻结**：新增 `docs/设计冻结-v3.23.md`；v3.23 发布前只做 Bug/安全/兼容/文档与发布收口，不新增功能/页面/引擎/导入格式/同步协议；新功能需用户明确解冻并放 v3.24+。
- 测试：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **817 通过 / 4 跳过**；release APK **92.3MB / 96,828,559 字节**，SHA-256 `fdb2ff3788159443cce825d370a4b412a87ed003073780e6f3afee5fde1589f4`，`3.22.0+31`，正式签名 `25b3dbfc…`。vivo V2148A 备份到 `build/backup_phone_enhancements_20261219/data.tar` 后以 root `pm install -r --skip-verification` 安装成功，冷启动 `TotalTime: 586 ms`。

**刷题页按钮固定槽位（2026-12-19 晚）**

- 普通刷题页（`PracticeSessionPage`）的「提交答案 / AI 判分」与提交后的「下一题 / 查看本次结果」占用同一个按钮槽位；提交后按钮不位移。
- 客观题结果卡（你的答案/正确答案/解析）与主观题评分/参考答案统一移到按钮下方；模拟考页、判分与数据逻辑不变；手动评分保留。
- 新增 360×800 布局回归测试（提交前后主按钮 left/top 不变、正确答案在按钮下方、点下一题仍前进）。
- 验证：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **803 通过 / 4 跳过**；release APK **92.3MB / 96,762,927 字节**，SHA-256 `0922c64932ed78eec7fc4bee41b16569e1cd360f971d9be517d5fda7d73b593e`，`3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a。vivo V2148A 备份后以 root `pm install -r --skip-verification` 安装成功，冷启动 `TotalTime: 682 ms`。

**Bug 检查与修复（2026-12-19 晚）**

- 模拟考：修复限时到点自动交卷失败时的自动重试循环。原 catch 无条件 `_startTimer()`，剩余时间 ≤0 时会立即再次自动交卷；现仅在剩余 >0 时重启，已到点失败保留页面供手动重试。新增回归测试（一次性失败仓库，断言不会自动重试）。
- TTS 设置：修复切换引擎时旧的音色列表请求晚到污染新引擎的问题。增加 `_voicesRequest` 代次，切换时递增并复位 loading，晚到结果丢弃；新增 Completer 延迟请求回归测试。
- 其余审查项（KDF 参数上限可被远端放大、模型安装 fallback 非原子）暂列为风险观察，详见 `docs/Bug检查记录-v3.23.md`。
- 验证：`dart analyze --fatal-infos` / `flutter analyze --no-pub` No issues；`flutter test --no-pub` **802 通过 / 4 跳过**；release APK **92.3MB / 96,762,927 字节**，SHA-256 `0564454a93312868174dc400817755f9fd0c642a4f1667862890d618b9b895c8`，版本 `3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a。vivo V2148A 备份后以 root `pm install -r --skip-verification` 安装成功，冷启动 `TotalTime: 601 ms`，SQLite/WAL 保留。

**移除 Edge 在线引擎（2026-12-19 晚）**

- 决定：移除 `flutter_edge_tts` 与 Edge 在线朗读。原因是其 Edge v2 认证片段为 LGPL-3.0-or-later、Dart AOT 静态编入导致合规需长期维护，且 Edge 是非官方端点；保留系统语音（默认）、Azure（用户自带 Key）与 Kokoro 离线（模型按需下载/导入）三引擎。
- 依赖：移除 `flutter_edge_tts` 及其 `dependency_overrides`；`flutter pub get --offline` 同时移除仅由它引入的 `audio_decode`。`pubspec.lock` 现在不含这两个包。
- 代码：删除 `edge_tts_engine.dart`、`license_notices.dart`；`TtsEngineKind`、`TtsService`、设置页云端同意文案、`AppSettings.ttsEdgeVoice` 与相关测试移除 Edge 分支。旧 `tts_engine=edge` 设置由 `fromWire` 回退系统语音（新增测试）；关于页保留通用“开源许可”入口（Flutter `LicensePage`）。
- 合规材料：删除 `third_party/flutter_edge_tts/`、`LICENSES/`、Edge live 测试与 LGPL 专用测试；`docs/LGPL合规复核.md` 改为历史决策记录并列出重新引入须重做事项；`THIRD_PARTY_NOTICES.md` 移除 Edge/LGPL 声明。当前无 LGPL/AGPL 依赖。
- 文档：README、`docs/TTS朗读与模型下载.md`、`docs/发布前验证与人工听辨清单.md`（删除 Edge 人工听辨小节）、`docs/交接-v3.23.md` 同步为三引擎口径。
- 验证：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **800 通过 / 4 跳过**；release APK **92.3MB / 96,762,927 字节**（SHA-256 `9b9fa34c007a72d0de89b82c21b93bdfb990e3b56bf148ff96eca499f7a96ee5`，`3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a），APK 内无 `LICENSES/` assets（此前 97,024,023 字节 → 减少 261,096 字节）。
- vivo V2148A：先备份 app 数据到 `build/backup_phone_noedge_20261219/data.tar`（147,456 字节），按用户要求以 root 执行 `pm install -r --skip-verification` 安装成功；唤醒后冷启动 `Status: ok`、TotalTime 458 ms，SQLite/WAL 保留。未升版本、未合并 main、未发布。

**LGPL-3.0-or-later 合规复核（flutter_edge_tts，历史记录）**

- 组件事实：`flutter_edge_tts 0.0.3` 的 Edge v2 认证片段（`lib/src/utils/edge_tts_utils.dart`）为 LGPL-3.0-or-later，Copyright (C) 2025 rany；包其余为 MIT；Flutter/Dart AOT 将其静态编入 `libapp.so`，按 LGPLv3 §4(d)(0) 准备对应源码与完整应用源码/重建说明。
- 仓库：新增 `LICENSES/GPL-3.0.txt`，将 `LICENSES/LGPL-3.0-or-later.txt` 改为 GNU 官方文本；新增 `third_party/flutter_edge_tts/`（未修改库源码，lib/pubspec/LICENSE/NOTICE/README/CHANGELOG/包内 LICENSES）；`dependency_overrides` 指向该目录，`pubspec.lock` 改为 `source: path`，构建直接使用仓库内源码。
- 应用内：新增 `lib/core/license_notices.dart`，在 `main()` 注册 LGPL 条目（版权、对应源码、GPL/LGPL 全文）；设置 → 关于新增“开源许可与 LGPL 声明”卡片与“查看开源许可与对应源码”按钮；两份许可证作为 assets 打进 APK 并可离线阅读。
- 文档/测试：新增 `docs/LGPL合规复核.md`（§4(a)–(e) 逐条核对、重建/替换/安装步骤、发布 tag 要求、非法律意见声明）；更新 `THIRD_PARTY_NOTICES.md`、`README.md`、`third_party/README.md`；新增 `test/license_compliance_test.dart`（3 条）与关于页许可页测试（1 条）。
- 验证：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **803 通过 / 5 跳过**；release APK **92.5MB / 97,024,023 字节**（SHA-256 `cf3b56d5…`，`3.22.0+31`，正式签名 `25b3dbfc…`，arm64-v8a）；APK 内两份许可 assets 已核对。
- vivo V2148A：先备份 app 数据，按用户要求以 root 执行 `pm install -r --skip-verification` 安装成功；冷启动 `Status: ok`、TotalTime 751 ms，SQLite/WAL 保留。
- **仍未关闭**：对外发布前需要律师意见；Release tag 必须指向实际构建 APK 的提交并在 Release 页面链接 LGPL 声明/对应源码；商业发行前复核 LGPL §4(e) 的 User Product/Installation Information 是否触发。未升版本、未合并 main、未发布。

**TTS 体验优化与发布前验证（2026-12-19 晚）**

- TTS 设置页：Azure 新增「保存并测试连接」（保存当前 Region/Key 后读取音色，成功/失败提示）；
  Kokoro 下载显示进度百分比，下载/导入/删除失败统一用红色错误文字；试听执行期间禁用按钮防连点。
- 合成音频缓存上限 **64 MB**：每次写入后从最旧文件裁剪，保留刚写入的当前音频；仍可在设置页手动清除，缓存不进入备份/同步。
- 发布前验证：新增默认跳过的真实 Edge 合成 live 用例 `test/edge_tts_live_test.dart`（`EDGE_TTS_LIVE=1`）；
  主机上通过应用 `EdgeTtsEngine` 封装返回非空 MP3（探针 25,920 字节）；Argon2id 生产参数主机计时约 295/225 ms，旧 PBKDF2 约 678/655 ms。
- Edge 许可证：新增 `LICENSES/LGPL-3.0-or-later.txt` 与第三方声明，并加许可证守卫测试；该轮尚未完成 LGPL 合规复核（后续见上一条 LGPL 合规复核）。
- 范围决定：设备矩阵扩展（其他厂商 ROM / Android 14–16）现在和以后都不再排期、不作为发布门槛；
  需要人工听辨的步骤保留在 `docs/发布前验证与人工听辨清单.md` §3，由用户之后执行。
- 测试：`flutter analyze --no-pub` No issues；`flutter test --no-pub` **799 通过 / 5 跳过**
  （新增 3 条通过：缓存裁剪、Azure 测试连接、Edge 许可证守卫；新增 1 个默认跳过的 Edge live 用例）。
- 本地 release 构建通过：**92.4MB / 96,877,837 字节**（SHA-256 `5ebb8435…`，版本仍为 `3.22.0+31`，正式 release 签名 `25b3dbfc…`，arm64-v8a）；`aapt2` 核对 `allowBackup=false`、`INTERNET`、`POST_NOTIFICATIONS`；无 KGP 警告。
- vivo V2148A 备份后以 root 权限覆盖安装（绕过安装包验证）成功；冷启动 `Status: ok`、TotalTime 656 ms，SQLite/WAL 数据保留。未升版本、未合并 main、未发布。

**依赖与构建技术债清理（Built-in Kotlin / compileSdk 37 / ONNX 固定）**

- 移除 EOL 且已为空包的 `sqlite3_flutter_libs`（`sqlite3 3.9.3` 通过 hooks 自带原生库）；升级
  `go_router 18.2.1`、`material_ui 1.14.0`、`path_provider 2.1.7`。
- 设置 `compileSdk 37` 并升级 `flutter_local_notifications 23.2.0`（只用于权限/渠道查询，排程仍走
  `AlarmClockPlugin`）；23.x 已迁移 Built-in Kotlin。
- 启用 AGP 9 Built-in Kotlin 与新 DSL（`android.builtInKotlin=true`、`android.newDsl=true`）；
  `flutter_tts 4.2.5`、`rusto_flutter 0.4.1`、`flutter_onnxruntime 1.10.0` 使用 `third_party/` 本地补丁移除 KGP 应用；
  `audioplayers_android 5.3.0` 使用本地补丁移除仅用于上游单测的旧 `android-junit5` Gradle 插件，见 `third_party/README.md`。构建输出不再出现 KGP 警告。
- 固定 `flutter_onnxruntime 1.10.0` / `sherpa_onnx 2.0.4` / `onnxruntime-android 1.28.0`；
  `patchSherpaNativeLibs` 增加补丁后旧符号版本残留检查。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **796 通过 / 4 跳过**；
  本地 release 构建 92.3MB（96,812,277 字节），无 KGP 警告；
  vivo V2148A 真机插件冒烟通过（系统 TTS 语言列表、BGE ONNX 推理、RustO OCR）。
  Argon2id 生产参数用例的超时从默认 30 秒放宽到 2 分钟，避免 CI 并发下的偶发超时。
  详见 `docs/技术债清理.md`。

**TTS 朗读引擎（系统 / Edge / Azure / Kokoro 离线）与模型按需下载**

- 设置新增「朗读与听写」页（`/settings/tts`）：总开关（默认关）、引擎（系统语音 / Edge 在线 / Azure 在线 / Kokoro 离线）、
  首选语言、语速、正面/答案自动朗读、系统音色、Edge/Azure 音色、Azure Key/Region、Kokoro speaker 与镜像地址。
  设置全部存 `app_settings`，不新增 schema；Azure Key 只存 `flutter_secure_storage`，不进数据库/备份/同步。
- 新增朗读协调器：系统语音走 `flutter_tts 4.2.5`；Edge 走 `flutter_edge_tts 0.0.3`；Azure 走
  `flutter_azure_tts 1.0.0`；Kokoro 走 `sherpa_onnx 2.0.4`。云端/离线合成结果按文本+音色+语速缓存为本地音频，
  系统语音不缓存。TTS 与现有 AudioPlayback 共用 owner，同一时刻只发一种声音，离开复习页/销毁时停止。
- 复习页/混合复习页顶部新增朗读按钮：未揭示读题目、揭示后读答案；选择题读题干/正确项；填空未揭示把空读作「空白」；
  朗读前清理 HTML、LaTeX、代码块、URL 与 media 引用。自动朗读由总开关和正面/答案开关共同控制。
- 云端引擎需要用户先打开「我了解文本会发送到 Microsoft」；首次切换引擎会弹确认。Edge 非官方公开 API，可能随上游变化；
  系统语音/本地 Kokoro 不联网。复习页与混合复习页新增普通/默写/听写输入模式：默写看题面输入答案，
  听写听语音输入（需先启用朗读，支持重播与慢速），核对后仍由用户在四档里评分；没有文字答案的卡退回普通模式。
  复习页底部改为「全局/普通/默写/听写」快速切换胶囊；全局默认存 `app_settings.review_input_mode`，
  各科目可在「学习参数」覆盖并写入 `decks.config_json.review_input_mode`（省略=跟随全局；`DeckConfig` schema 仍为 3），
  混合复习按当前卡所属科目生效。
- Kokoro 模型 **不随 APK 打包**，只在用户点击「下载模型」或「导入模型包」后安装：
  `kokoro-int8-multi-lang-v1_1.tar.bz2`（147,052,523 字节，解压约 215MB，SHA-256
  `259c9c8bc906d6078e4e0570421885dabb68b539c2f970fcbb890a58eeaf3e9c`），下载按「自定义 https 镜像 → 内置镜像
  （gh-proxy.com / ghproxy.net / gh-proxy.org）→ 官方 GitHub 最后回退」，也支持本地导入；不把境外站点直连视为可靠路径；
  下载/导入前都校验大小与 SHA-256，失败不改动已有模型；不自动下载。模型安装到应用支持目录 `tts/models/`。
- 构建：`flutter_onnxruntime` 的 ONNX Runtime 1.28.0 与 `sherpa_onnx` 的 1.28.2 符号版本冲突；
  `android/app/build.gradle.kts` 构建期从 AAR 取 1.28.0 的 `libonnxruntime.so`，并把 sherpa c-api 的
  `VERS_1.28.2` 版本需求和 ELF hash 对齐到 1.28.0（生成物不进仓库）；同时补充 Android 11+ 的 TTS_SERVICE query。
  升级 `flutter_onnxruntime` / `sherpa_onnx` 时必须重新验证该补丁。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **796 通过 / 4 跳过**（TTS 相关新增 39 条：默写/听写 12 条 + 镜像优先/回退 2 条 + 按科目覆盖/快速切换 3 条）。
  本地 release 构建约 92.3MB（96,812,277 字节，版本仍为 3.22.0+31，正式 release 签名）。
- vivo V2148A 实测：同签名覆盖安装启动正常；系统语音试听无错误；手动放置 Kokoro 模型后离线试听成功生成
  79,376 字节 WAV（测试后已删除手动模型/缓存并恢复为未启用/系统语音）。真实模型下载集成测试通过：仅官方源首次 60s 超时，内置镜像优先后进度 1%→100%、SHA-256 通过并安装，模型目录 215,227,172 字节。Edge/Azure 未实测，模型导入 UI 未做真机走查，未人工听辨音质。
  详见 `docs/TTS朗读与模型下载.md`。未升版本、未合并 main、未发布。

**同步口令抗离线暴力破解：Argon2id + 高熵随机口令**

- 新同步包改用 Argon2id（m=64 MiB、t=3、p=4、16 字节随机 salt → 32 字节密钥）派生 AES-256-GCM 密钥；
  信封版本 3，`kdf.alg=argon2id`，携带 `memory_kib`/`iterations`/`parallelism`。旧 PBKDF2-HMAC-SHA256
  （210000 次）包仍可读取合并；旧版 App 会因版本/KDF 不支持拒绝新包，两台设备需同时升级。
- 同步页、刷题同步页新增「生成随机口令」（32 位小写十六进制，128 位 CSPRNG）与「复制口令」；
  口令轮换对话框也可生成随机新口令并自动填入两次；原有至少 6 位校验保留，旧口令仍可用。
- 复用已有 `cryptography` 2.9.0 的 Argon2id，不新增密码库、不自写密码算法。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **725 通过 / 4 跳过**。
  新增 Argon2id 默认参数/往返、旧 PBKDF2 兼容、参数校验、随机口令生成与同步页按钮测试。
  主机 benchmark：Argon2id 64 MiB / 3 次 / 4 并行约 0.19–0.29 秒；真机耗时与旧版互通尚未实测。
  单测通过 `test/flutter_test_config.dart` 注入低成本 Argon2id 避免并发超时；生产默认与 `sync_crypto_test` 显式用例仍为 64 MiB / 3 / 4。

**刷题模拟考与错题弱点分析**

- 题库页新增「模拟考（限时组卷）」：按当前章节范围抽客观题（单选/多选/判断/填空），
  支持 10/20/30/50/全部题量，限时 10/20/30/45/60 分钟或「不限时」，可选随机抽题；
  已有未完成模拟考时可「继续考试 / 重新组卷 / 放弃」。
- 考试中不即时显示对错与解析；支持答题卡、上一题/下一题、倒计时（剩余 ≤60 秒变红）、
  到点自动交卷；作答与题号自动保存，退出保留进度且计时不暂停；模拟考会话独立保存，
  不覆盖普通刷题的 `activeSession` 断点。
- 交卷（手动二次确认）时通过 `PracticeRepository.submitExam` 在单次保存内统一判分、
  更新每题统计（未作答按答错、`lastAnswer='未作答'`）、写入考试记录（最多 50 条，最新在前）
  并清空未完成会话；成绩页显示得分率/答对/答错/未作答、章节表现与错题回顾；
  题库页显示未完成模拟考卡片与最近 3 条记录。
- 新增错题弱点分析（确定性统计规则）：反复错（答错 ≥3 次）、回生（曾答对 ≥2 次但最近答错）、
  易忘（作答 ≥2 次且错误率 ≥50%）、新错（仅作答 1 次且答错）、偶错（其余错题）；
  排除主观题、未答错题与已手动标记掌握题；题库页显示薄弱分布，点类型胶囊按 `weak=<wire>`
  只练该类错题；练习筛选与统计共用同一分类函数。
- 持久化：`PracticeData` 新增 `activeExam`/`examHistory`，Drift 存储使用 meta 键
  `active_exam_v1`/`exam_history_v1`（不新增表、不改 schema v1）；文件 JSON 与刷题备份自动携带；
  模拟考会话与记录不进入刷题同步包 v3（本机数据）。删除题库、重置统计、重新导入同名题库会清理相关模拟考数据。
- 新增路由 `/practice/exam/:id`；`/practice/session/:id` 支持 `weak` 参数。文档见
  `docs/刷题模拟考与薄弱分析.md` 与 `docs/交接-v3.23.md`。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **741 通过 / 4 跳过**。
  新增弱点分类/汇总/筛选（3 条）、模拟考判分/仓储原子交卷/历史上限/清理/JSON 与 Drift meta（6 条）、
  模拟考页面流程/题库入口/设置/窄屏（6 条）、弱点筛选页面（1 条）。本地 `flutter build apk --release --no-pub` 校验通过（83.0MB，pending 代码/版本仍 3.22.0+31）；未做真机 UI/计时恢复；未升版本/未发布。

**FSRS 自定义权重与实验性参数优化器**

- 学习参数页新增「FSRS 参数（高级）」：导入 21 个权重（JSON 数组或逗号/空格/分号/换行分隔，按 `fsrs` 2.0.1 上下界校验）、
  复制当前权重、恢复默认；`DeckConfig.fsrsParameters` 写入 `config_json.fsrs_parameters`，
  `DeckConfig.currentSchemaVersion` 升为 3（旧 schema 1/2 可读，保存写 3；旧版 App 解析 schema 3 会回退默认）。
  `FsrsV6Engine` 使用自定义权重（含 `initial`/`review`/`decay`/`intervalFor`），默认仍保持 `fsrs` 2.0.1 默认权重。
- 新增实验性优化器页 `/deck/:id/fsrs`：引入 `fsrs_dart 0.3.0`（官方 `fsrs-rs 7.0.0` FFI，仅用于参数优化/评估，
  实际调度仍由 `fsrs 2.0.1` 负责）。按当前牌组（含子科目、未删除卡片）的 `review_logs` 映射训练样本：
  过滤 `card_id IS NULL`/已删除卡，`elapsed` 用相邻 `reviewed_at` 真实时间差（不用 `elapsed_ms`/`elapsed_days`），
  `state_before` 0→新卡起点、1/2/3→learning/review/relearning，`numRelearningSteps = relearnStepsMin.length`。
- 门槛与安全：训练样本至少 300 个才调用优化器；`FsrsNotEnoughDataException` 转为「数据不足」提示；
  训练后 log loss 需比当前参数至少降低 0.001 且 21 个训练参数通过现有调度器边界校验才允许应用；
  页面展示日志/卡片/样本数、当前/训练后 log loss 与 RMSE bins、训练耗时、训练参数与
  「S=7天、D=5」已复习卡片四档间隔预览；未达门槛按钮禁用；确认后才写入牌组配置，
  返回学习参数页后可「撤销上次应用」；离开页面后可用「恢复默认」或重新导入。
- 依赖与构建：新增 `fsrs_dart 0.3.0`（MIT）、`native_toolchain_rust 1.1.2`、`toml 0.18.0`；
  原生库来自 `fsrs-rs 7.0.0`（BSD-3-Clause），构建 hook 从 GitHub Release 下载预编译库并做 SHA-256 校验，
  失败回退 Rust 编译；已登记 `THIRD_PARTY_NOTICES.md`。APK 增加 `lib/arm64-v8a/libfsrs_dart.so`（539,744 字节），
  本地 release 构建约 83.6MB（87,695,349 字节；pending 代码、版本仍 3.22.0+31）。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **755 通过 / 4 跳过**。
  新增自定义权重解析/校验/schema/引擎/持久化 6 条、优化器服务 2 条、优化器页面 4 条、
  学习参数页导入/复制/保存/恢复默认与优化器应用/撤销流程 2 条。vivo V2148A 真机覆盖安装本轮 pending release 包
  （同签名/同 versionCode，数据保留），启动正常；手机当前无科目/日志，未走真机 UI 全流程；真机优化器运行证据来自独立 arm64 探针（1800 item 训练 21ms）。
  详见 `docs/FSRS参数优化.md`、`docs/FSRS参数优化-spike报告.md` 与 `docs/交接-v3.23.md`。未升版本、未合并 main、未发布。

## 3.22.0 — 2026-12-18

**刷题 SQLite、选项随机、独立同步（纯文本 + 可选进度）与口令轮换**

- 选项随机：默认开、跨重启记住；练习页提供「选项随机」开关，复习选择题共用同一设置。
  跳过「以上都对/都不对」等依赖顺序的选项；当前作答反馈按本次显示顺序，历史/错题本/CSV/打印仍使用原始顺序字母。
- 刷题数据迁到独立 SQLite（`practice.sqlite`），首次加载从旧 `practice_v1.json` 幂等迁移（保留旧文件与 `.bak`），
  按题库/题目/每题统计分行存储并带 `updated_at`/`deleted_at`，不修改主库 schema、FSRS 或主备份。
- 新增 `/practice/sync` 独立刷题同步页（刷题页「更多」→「刷题同步」）：独立 WebDAV/GitHub/Gitee/文件夹配置、
  独立安全存储凭据、独立设备 ID 与独立同步口令；`paper_space.practice` 包只同步题库、题目**纯文本**与可选的
  每题作答进度，不包含图片等媒体、未完成断点、AI 设置、FSRS 数据；逐行 LWW + 墓碑，同时间冲突按内容确定性裁决。
- 同步页新增「作答进度同步」开关（默认开）：关闭后本机包不带 `stats`，合并时也忽略对端进度；重新开启并同步时
  清空对端包历史，重新读取现有包补回进度。
- 同步协议升级到 v3：题目 payload 发送前移除 `images`/`image`，合并时保留本机已有图片；新题不带图；
  不再生成或上传独立图片资产文件，删除 `SyncAssetProvider` 和图片资产读写实现。上一版上传的远端
  `practice_asset.*.b64` 变为遗留文件，不回收也不再参与同步。
- v3 保留增量基线 v2 规则：每台设备的单调 `seq`、`seen` 确认、缺基线/新对端/部分失败回退全量、已合并序号不重复合并、
  数据与确认未变时不重复写包、同机调用串行化；旧 v1/v2 包不再兼容，两台设备需同时升级。
- 口令轮换：先用旧口令解密并合并全部现有刷题包，再经 `SyncPackageDeleter` 删除远端旧口令刷题包（Folder/WebDAV/
  GitHub/Gitee 都实现，非法设备 ID 拒绝），用新口令写入本机全量包；开启自动同步时更新安全存储口令。
  其他设备必须改用新口令；它们本机的数据不会丢，但离线新增数据需在新口令下重新上传。
- 启动自动同步：同步页开关默认关；认证口令只在开启时存独立安全存储。启动首帧后先以安全存储口令做闸门——
  无存口令时不打开/创建 `practice.sqlite`、不构造同步服务；有口令时才执行「先合并、后写包」，
  失败只记诊断不弹窗、不挡首屏。`loadForSync` 只读取当前介质的凭据，不读其他介质 Token/密码。
- GitHub/Gitee 宿主同步：GET 请求遇到短暂 TLS/连接错误重试 4 次，写入/删除重试 3 次；自带客户端在网络错误后
  新建客户端，避免坏连接影响后续请求；超时不重试，HTTP 状态码语义不变。
- 同步页结果卡不再显示图片资产统计，说明改为「题目纯文本 + 可选进度；图片只留在本机」。
- 新增两份完整格式规范：`docs/题库完整格式要求.md`（题库导入/导出 JSON、刷题备份、SQLite schema v1、v3 同步包）与
  `docs/复习库完整格式要求.md`（CSV/APKG 导入、`.paperbak` 备份 ZIP、主库 schema v8、完整/进度同步载荷）。
- 测试：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **719 通过 / 4 跳过**。
  新增纯文本/图片边界、本机图片保留、进度开关与历史重置、口令轮换、启动闸门、轻量配置读取、各介质删除旧包测试。
  真实 WebDAV/GitHub/Gitee 临时账号经桌面 harness 验证通过（纯文本包、无媒体、进度关闭/重开、轮换后旧口令失败/新口令收敛）；
  手机 vivo V2148A 与平板华为 DBY-W09 经 WebDAV 完成 v3 双机回归（图片不入远端包/本地保留、进度关闭/重开、页面轮换口令、旧口令失败、新口令收敛）；
  手机端 v3 启动自动同步经文件夹介质真机复测（冷启动自动生成 892 B 空题库包；COLD TotalTime 533 ms 仅单次观察），启动耗时前后对照与两台真机真实云端同时同步仍未验证。详见 `docs/刷题同步与选项随机.md`。

## 3.21.0 — 2026-12-17

**刷题入口扩展与返回修复**

- 修复：从总览进入「统计」或「同步」后，手机按系统返回键会直接退出应用、无法回到总览。
  总览的「统计 ›」、未来 7 天到期/热力图、AI 建议入口与快捷入口统一改为 `push` 壳外页面，
  系统返回可回到总览。
- 入口扩展：总览无到期卡片状态、复习页空状态、单科复习结算页、混合复习结算页新增「去刷题」。
- 宽屏左侧导航（平板侧栏 / 640–1023dp rail）新增「刷题」入口；手机底部导航仍保持 5 项；rail 自适
  应滚动，横屏矮窗口不溢出。
- 系统分享 / 文件关联：其他应用分享或打开 JSON 文件/文本时可直接进入刷题导入预览；
  原生通道 `paper_space/intents` 读取文件到缓存（上限 16MB），导入完成后删除临时文件。
- Android 桌面长按快捷方式：「打开刷题题库」「继续上次刷题练习」（有断点时直接恢复会话）。
- 测试：新增总览/复习/结算页入口、宽屏 rail/侧栏、返回导航、分享导入、路由 extra 与
  AppIntentPayload 解析等回归测试；`flutter analyze --no-pub` 无问题，
  `flutter test --no-pub` **674 通过 / 4 跳过**。

## 3.20.0 — 2026-12-17

**独立刷题模块（不接入 FSRS）**

- 新增「刷题」模块：通过 AI 工作台预处理的外部题库 JSON 导入（单选/多选/判断/填空/主观题），
  独立存 `practice_v1.json`，不修改现有卡库/复习/同步数据。
- 客观题自动判分（填空归一化多答案）；主观题调用现有云端 AI 配置评分、显示得分率且不计入错题统计；
  AI 不可用时支持手动评分。
- 错题记录、错题重做、按章节筛选；按章节统计错题分布/错误率/主观得分率，支持导出章节统计 CSV 与错题 CSV。
- 入口：设置 →「刷题」及总览快捷入口；题库 JSON 格式与 AI 转换提示词见 `docs/刷题模块-题库格式.md`。
- 断点续刷、答题卡、退出确认；题库页支持随机顺序、只练未做、按章节/题型筛选、重做本题与重做错题。
- 导入支持剪贴板 JSON、同名题库合并/替换；支持导出题库 JSON、导出/恢复刷题备份；
  数据文件采用 `.bak` 回退、写入串行化与内存缓存。
- 主观题 AI 评分支持 reasoning_effort 设置、120 秒超时与防提示注入；页面显示模型与耗时，
  评分反馈写入统计；错题可移出错题本，章节统计 CSV 增加未作答/正确率列。
- P2 推进：题库页新增「题库」页签（全文搜索题干/选项/解析/答案、按章节与题型筛选、题号定位 `12` / `#12` / `第12题`、单题练习）；
  导入预览支持逐题编辑（五种题型、可改题型）、移除单题、统一章节、去多余空白、按标准化题干去重，修正校验不过会禁用导入；
  题库页新增打印版 HTML 导出（练习卷/含答案解析，浏览器打开后打印或另存为 PDF，内嵌题目图片）。
- 测试：新增合并/替换、断点续刷、备份恢复、错题移出、推理强度透传等测试；
  新增搜索/题号定位、题目校验、批量修正、打印版 HTML 与导入预览编辑组件测试；
  `flutter analyze --no-pub` 无问题，`flutter test --no-pub` **663 通过 / 4 跳过**。

## 3.19.0 — 2026-12-17

**发布摘要（3.19.0+28）**

- 同步：仅进度包、多对端逐份合并、启动自动同步、增量同步、口令轮换、设备名编辑，支持文件夹/SAF/WebDAV/GitHub/Gitee。
- OCR：拍照扫描与结果页修复（权限闪退、编辑留白、图片随滚动、键盘收起、全屏放大），手机/平板 release 真机回归通过。
- AI / 语义检索：ANN 索引与 5000 卡预建/补齐/失效链路；真实 bge 5000 卡真机 golden top1/top5 = 22/25，自召回 100/100。
- 工程与发布：CI 降用量（文档推送不触发、PR 才构建 release APK、不再上传 artifact）；MIT 许可证、第三方许可说明、历史敏感值清理；公开仓库 `morangsu/paper-space-public`；正式 release keystore 签名 APK（SHA-256 校验文件随 GitHub Release 发布）。
- 验证：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 632 通过 / 4 跳过；公开仓库 CI（PR 的 analyze+test+build-release-apk、main 的 analyze+test、guard-main）均通过。

**优化清单 P2-1：开启 R8 压缩（82.0MB）+ 补插件注册类 keep 规则**

- `android/app/build.gradle.kts` release 构建 `isMinifyEnabled = true` / `isShrinkResources = true`；
  APK 91.4MB → **82.0MB**（实测 arm64-v8a 单包）。
- `android/app/proguard-rules.pro` 增加 `-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }`：
  Flutter 引擎通过反射加载它，R8 开启后会因无静态引用被裁掉，启动即 `ClassNotFoundException`。
- 真机实测（vivo V2148A / Android 13，整机测试机，按用户授权卸载重装）：R8 release 包可启动、
  能过引导进入总览、AI 页本地检索显示「已就绪 · 语义向量（bge-small-zh int8）」，无崩溃。
- 注意（本地构建坑）：Flutter 3.50.3 的 `flutter build --no-pub` 不会重新生成
  `GeneratedPluginRegistrant.java`（`regeneratePlatformSpecificToolingIfApplicable` 仅在 `shouldRunPub` 时执行）。
  之前为绕开集成测试注册残留而删掉该文件后，`--no-pub` 构建出的 release APK 会缺插件注册类；
  需先跑一次 `flutter pub get --offline`（重新生成，含 dev 插件 integration_test），
  再手动去掉 release 注册里的 integration_test 项后 `--no-pub` 构建。CI 的 `flutter pub get` 正常不受影响。

**优化清单 P1-4：WebDAV 密码移入安全存储 + 明文备份提示 + 关闭系统自动备份**

- 新增 `lib/features/sync/sync_secret_store.dart`：`SyncSecretStore` 抽象 + `SecureSyncSecretStore`
  （flutter_secure_storage，Android 上受 Keystore 保护）+ 测试用 `InMemorySyncSecretStore`。
- `SyncSettingsRepository`：WebDAV 密码改存安全存储，不再写 `app_settings`（明文列保存时清空）；
  旧版本遗留的明文密码在首次 `load()` 时自动迁移到安全存储并从 SQLite 清掉（迁移失败退回旧值，功能不坏）。
- `AndroidManifest.xml` 显式 `android:allowBackup="false"`：系统自动备份不再带走未加密的本地库与偏好。
- 「数据与隐私」导出说明补充：本机备份包 `.paperbak` 是明文 zip，请自行放到可信位置/自行加密。
- 新增 `test/sync_secret_store_test.dart`（4 条）：保存后 DB 无明文、清除后安全存储清空、旧明文首读迁移、无密码不炸。
- 全量 `flutter test --no-pub`：**555 通过 / 1 跳过**；`flutter analyze --no-pub` No issues。

**优化清单 P1-5：大字号布局溢出修复 + 页面冒烟扩面**

- 总览「未来 7 天到期」柱状区的列容器从固定 `SizedBox(height: 104)` 改为
  `ConstrainedBox(minHeight: 104)`：系统字号 1.3×/1.5× 时数字与星期文字变高不再底部溢出
  （原实测 1.3× 溢出 8px）。
- `PaperPill`（科目/筛选胶囊）的标签改为 `Flexible` + 单行省略：360 宽 + 1.5× 时
  复习页顶栏科目名不再把 Row 撑破（原实测右侧溢出 19px）。
- 新增 `test/page_smoke_more_test.dart`（22 条）：设置/统计/编辑器/AI 四页 × 360×800、
  412×915；另加 1.3×/1.5× 系统字号下总览/复习/卡库/AI/设置/统计/编辑器 7 页整页冒烟。
- 全量 `flutter test --no-pub`：**551 通过 / 1 跳过**；`flutter analyze --no-pub` No issues。

**优化清单 P0-1：修 CI release 构建（AGP 9.3.2）**

- `android/settings.gradle.kts` 的 AGP 从 9.3.1 升到 **9.3.2**。
- 原因：AGP 9.3.0/9.3.1 的 lint 在 JDK 17 上 `JavaDocParser` 报 `NoSuchMethodError: java.util.List.removeLast()`
  （Google issue 522845800，JDK 21 API 泄漏进 intellij-core）；CI 用 JDK 17，`build-release-apk` 的
  `:camera_android_camerax:lintVitalAnalyzeRelease` 因此失败。9.3.2 的 release notes 明确修复该问题。
- 本地验证（JDK 21）：`flutter build apk --release --no-pub` 成功，verbose 日志确认
  `:camera_android_camerax:lintVitalAnalyzeRelease` 实际执行并通过，产物 3.18.0+27 / 87.2MB。
- 远端 CI（JDK 17）：提交 `ce681f0` 的 run `49493323021` 两个 job 均 success，`build-release-apk` 通过（原先红在 `camera_android_camerax:lintVitalAnalyzeRelease`）。

**优化清单 P0-3：版本号不再写死**

- 新增 `lib/core/app_version.dart`，从构建注入的 `FLUTTER_BUILD_NAME` /
  `FLUTTER_BUILD_NUMBER` 取版本（与 `pubspec.yaml` 的 `version:` 一致，可被
  `--build-name` / `--build-number` 覆盖）。
- 备份/同步包 manifest 的 `app_version` 不再写死 `1.0.0+1`；关于页的版本
  不再写死 `2.1.0`。两处都改取同一来源。
- 新增测试：`test/app_version_test.dart`（导出包版本 == pubspec 版本，先红后绿）、
  `test/about_version_test.dart`（关于页显示注入版本，不含 2.1.0）。

## 3.18.0 — 2026-12-15

**混合复习页加入撤销**

- 混合页 `_grade` 走同一个 `submitReview`（真实 FSRS），评分前后
  `_captureSnapshot` + `_siblingIdsOf`，`_armUndo` 10 秒窗口；`_undoLast` 调
  `undoLastReview`，退回 `_index` 并清答题态，`_recomputeFinishedDecks()` 撤回
  「已完成科目」提示。
- 复用 `ReviewControls(onUndo:)` 小字撤销，key 前缀 `mix-` → `mix-undo`。
- 修 `undoLastReview` 模式 B 假预留：`alwaysReserved` 与 `submitReview` 完全镜像。
- 测试：`test/mix_undo_test.dart`、`test/mix_undo_ui_test.dart`；全量 527 通过 / 1 跳过。
- 真机（vivo V2148A）：混合页显示答案→良好→撤销，进度 3/21 回 2/21，同一张卡，撤销按钮消失。

## 3.17.0 — 2026-12-15

**撤销按钮改小（显示答案右上角小字）**

- 卡片上方 77×36dp 胶囊 + 150ms `AnimatedSize` 改为「显示答案」右上角 40×28dp
  小字按钮：无底色、text3 灰、12 号字、字重 500、无动画、无位移。
- `ReviewControls` 顶部固定 `SizedBox(height: 28)` 占位，防按钮上下跳；key `${keyPrefix}undo`。
- `test/undo_ui_test.dart` 扩 4 条几何断言；全量 525 通过 / 1 跳过。
- 真机：按钮 bounds `[837,1779][957,1863]` = 40×28dp，显示答案位置不变。

## 3.16.0 — 2026-12-14

**混合复习中断恢复 + 预留回收（修 v3.15 回归）**

- `startMixedSession` 写 `mix_queue_json`（`{cardIds, deckIds, deckNames}`），会话 id 撞主键加 `-bump`。
- `resumableMixedSession` 只认同一天、`deck_id IS NULL`、`status=0`，剔除本轮已评卡并保持
  card↔deck 对应；`dispose` 只取消 timer 不调 `finishSession`。
- 开新批前关闭当天还开着但恢复不了的旧混合会话归还预留（修 v3.15 引入的预留累积）。
- 测试：`test/mix_resume_test.dart`（8 条）；反向验证：不写 `mix_queue_json` 1/2/3 红，
  不回收旧会话 7 红。
- 真机：2/22 → force-stop → 重启仍 2/22 同一张卡；连续进出 3 次 `reserved_review` 不涨。

## 3.15.0 — 2026-12-15

**复习中断恢复（同一天内）**

切出去接电话 / 进程被杀 / 重启，复习进度就没了。原因是 `review_sessions`
只存额度预留、**不存队列**，而 `main.dart` 启动时无条件关闭所有活跃会话。

### 规则：同一天内可恢复，跨天作废

隔天回来应该直接进新一天的复习——昨天的队列今天可能已经不 due（用户可能
在别的设备复习过），硬恢复等于给出过期队列；昨天的剩余额度对今天也没有意义。
边界是**本地日**，不是 5 分钟租约（接个电话超过 5 分钟回来仍应能恢复）。

### 改动

- **schema v8**：`review_sessions.card_ids_json` / `mix_queue_json`，纯加列
- **`closeAllActiveSessions` 只关「不是今天」的**；恢复与同步传 `forceAll: true`
  全关（它们会用备份计数器整表覆盖本地账本，预留必须归还）
- **`resumableSession()`** 按「本轮内」的日志剔除已评分的卡，全评完返回 null
- **进度显示把已完成的补回去**——第一版显示 0/18 看起来像进度被重置

### 真机验证

做 2 张 → `am force-stop` → 重启 → 进复习：进度 **2/20**，同一张卡继续。
旁证：旧版每次重启打印「清理了 1 个残留复习会话」，新版两次都没有。

`flutter test` 517 通过 / 1 跳过；反向验证：去掉同日判断 → 「跨天不能恢复」
变红；去掉进度偏移 → 「应显示 2/5」变红。

**未验证**：混合复习的恢复（schema 与 UI 都做了，真机没走完整流程）。

## 3.14.0 — 2026-12-15

**撤销评分**

复习时点错档位（该点「简单」点了「重来」）代价很大：FSRS 会把间隔砍掉
一大截，此前没有任何补救手段。现在评分后有 **10 秒**窗口可撤销。

### 为什么这个功能难做对

一次 `submitReview` 在同一事务里改了五处：`cards`、`review_logs`、
`daily_counters`、`review_sessions`、兄弟卡的 `buried_until`。
少恢复任何一处数据就自相矛盾（只改卡片不动日志，统计会把撤销掉的算进正确率）。

### 第一版做错了

`review_logs` 只存 `stability_after`，**不存评分前的值**。想「恢复成上一条
日志的值」是错的：新卡首评时上一条不存在，经历过 learning 步骤时也回不到原值——
结果是把卡片推进一个**从未存在过的状态**，比不撤销更糟。

改成评分前读出整行 `CardSnapshot`，撤销时按快照逐字段写回。

### UI 两个坑

1. 撤销条浮在卡片内（`Stack + Positioned`）真机**点不到**：卡片里的滚动区
   盖住了它，还压着「学习中」徽标。改放到卡片外面。
2. 6 秒窗口来不及——从点错到意识到就要一两秒，实测点的时候条已消失。
   改成 10 秒。

### 真机验证

```
00:41:02.696  [undo] arm card=39
00:41:03.781  [undo] tapped
00:41:03.809  [undo] SUCCESS card=39
```

card 39 日志从 2 条变 1 条；会话 `reserved_review` 从 19 回到 20。

**一个测试方法的教训**：前几轮以为"撤销没生效"，其实是 **adb 往返延迟**
让我在窗口外才点到。把「评分→点撤销」在设备端串起来执行才一次成功——
当"功能没反应"时，先排除测量的时序问题。

`flutter test` 509 通过 / 1 跳过；反向验证：删掉快照写回 → 5 条断言变红。

## 3.13.0 — 2026-12-14

**改用闹钟级调度（setAlarmClock）**

v3.12 的非精确闹钟在真机后台被 ROM 吃掉：闹钟从队列消失，通知没送达
（`dumpsys` 只剩 `alarm_cancelled`，logcat 无 receiver 调用）。前台能送达，
延迟 20 秒到近 2 分钟不等。

Flutter 的通知插件只能走 `setExact*`，拿不到闹钟级 API，所以写平台通道：

```
Dart ReminderService → MethodChannel → AlarmClockPlugin(Kotlin)
  → setAlarmClock() → AlarmClockReceiver → notify()
```

`setAlarmClock` 是闹钟级：系统在状态栏显示「下一个闹钟」，Doze 不延迟它，
多数 ROM 的省电策略让路。参考拾光课程表的做法。

### 踩到的坑：漏了 SCHEDULE_EXACT_ALARM

第一次实现完，`dumpsys alarm` 里什么都没有、logcat 也无报错——
因为我在原生层主动抛了「缺少精确闹钟权限」，异常被 Dart 层 catch 掉了。
补 `SCHEDULE_EXACT_ALARM` 与 `USE_EXACT_ALARM` 后两权限均 granted。

### 真机验证（后台送达）

```
23:55:29.465  AlarmClockReceiver: onReceive enter action=...REVIEW_REMINDER
23:55:29.480  AlarmClockReceiver: showNotification returned
```

App 在后台，23:55:00 触发、29 秒后送达。对比 v3.12：

| | v3.12 | v3.13 |
|---|---|---|
| `window` | `+1m21s` | **`0`** |
| `flags` | `0x20` | **`0x3`**（WAKE_FROM_IDLE） |
| 系统态度 | 普通闹钟 | **Next wake from idle** |

### 顺带

设置页新增「试一下」按钮，立刻发一条通知，不用等到设定时刻。
本轮就是靠它先证明「通知链路没问题，问题只在闹钟投递」。

`flutter test` 503 通过 / 1 跳过；`dart analyze` 无问题。

## 3.12.0 — 2026-12-14

**复习提醒**

补上间隔重复产品的最后一环：让到期的卡主动来找用户。此前纸间是纯被动的——
FSRS-6 算得很准，但用户必须自己想起来打开 App，而到期日恰恰最容易被忘掉。

### 只在「今天确实有到期卡」时才发

无条件每天弹通知最省事，但那会把提醒变成噪音，用户休学两天就会关掉通知、
再也不会开。所以每次重排前先查库，没卡就取消已排的闹钟。
设置页有「当前状态」卡实时说明为什么今晚不会响。

### 其余取舍

- **默认关闭**，理由同 v3.2 音频自动播放：默认弹通知的 App 会让人第一时间去关权限
- **非精确闹钟**：Android 14 起精确闹钟权限要用户手动去系统设置开，
  提醒差 1–2 分钟无所谓，不值得把用户卡在权限页
- **文案带真实数字**：「今天还有 2835 张卡等你复习」比「该复习了」有效
- 点通知直接进复习页

### 真机实测抓到两个只有真机能发现的问题

1. **第一版通知是静默的**：`sound=null vibrate=null defaults=0x0`，
   只在通知栏躺着。改 high importance 修复。
2. **渠道重要性一旦创建就永久锁定**：改 importance 后重装仍 `mImportance=3`。
   只能换新渠道 id（`review_reminder` → `review_reminder_v2`）重建。
   单测/analyze/构建全绿，问题只体现在系统最终怎么对待那条通知。

### 依赖与构建

- `flutter_local_notifications` **刻意停在 22.x**：23.x 要求 compileSdk 37，
  本工程是 36，升级会连带影响 camera / rusto_flutter / onnxruntime
- 必须开 **core library desugaring**（插件用 `java.time`，minSdk 24）
- manifest 加 `POST_NOTIFICATIONS`、`RECEIVE_BOOT_COMPLETED` 和
  `ScheduledNotificationBootReceiver`——**缺了重启后提醒会静默消失**

`flutter test` 503 通过 / 1 跳过；`dart analyze` 无问题。
反向验证：把 `nextOccurrence` 的边界判断改错 → 测试立刻变红。

## 3.10.0 — 2026-12-14

**平板宽屏适配**（首次在真实平板上跑断点，抓到两个真 bug）

三档断点（640 rail / 1024 侧栏）此前**一次都没在真实宽屏上跑过**。
本轮拿 HUAWEI DBY-W09（640×1024dp，正好等于两个断点常量的边界值）一跑，
横屏侧栏、竖屏 rail 都符合预期，但暴露了两个只在宽屏出现的真缺陷。

### 收藏飘带被筛选胶囊压住（宽屏）

右上角飘带被「自定义」胶囊压住，**胶囊既看不见也点不到**。

`kRibbonReserve = 56` 只参与了「要不要换行」的判断，**布局里没真的让位**：
筛选条靠右对齐，直接压到飘带底下。手机竖屏"看起来没事"纯属巧合——
一行放不下会折成两行，第二行恰好躲开；宽屏放得下不折，就压上了。

修复：同行分支补真实占位，常量改按飘带实际几何算
（`16 + 48 + 8 = 72`）。必须避开整个 48 宽点击盒子而不只是 22 宽图形，
否则那 26 宽的透明点击区照样抢走胶囊的点击。

### 宽屏凭空多留 88dp 底部空白

`navContentBottomInset` 不判断宽度，一律 `safe + 74`。但宽屏根本没有悬浮底栏
（导航已挪到左边），实测卡片下沿止于 552、视口 640，白空 88dp。

修复：`>= kNavRailBreakpoint` 时只让系统安全区。

### 新增 `test/tablet_layout_test.dart`（18 条）

6 视口（360×800 / 412×915 / 800×360 / 640×1024 / 1024×640 / 1280×800）× 3 断言：
飘带与胶囊不几何相交、卡片吃满可用高度、四档评分不压导航栏/不超视口。

两条断言都做了**反向验证**（把 bug 造回去确认真会红）。

## 3.9.0 — 2026-12-14

**去掉复习页重复 + 补页面级测试**（无 UI 变化）

### 两个复习页原本近 700 行是复制出来的

单科复习页与混合复习页各写了一份 `_buildControls` / `_showAnswerButton` /
`_ratingBar` / `_TypeChip` / `_FaceChip` / `_ChoiceOption`，逐字相同。

这已经在真实交付里造成过损失：v3.8 把「显示答案」改成 80% 透明度时，
单科页改了、**混合页漏了**，两页视觉不一致。

现在抽成 `ReviewControls` 与 `ReviewChips`（三个组件），改一处两页同时生效。
两页合计 1793 → 1338 行，新增共享文件 322 行。

### 页面级冒烟测试

新增 6 条：总览 / 复习 / 卡库 × 360×800、412×915 两个视口，
渲染真实 App（真实 router），断言无 overflow、且关键元素**完整落在底部导航栏之上**。

第一版只断言「在视口内」，把 v3.8 那个「被导航栏压住」的 bug 造回去，
**测试照样全绿**——因为它仍在视口内、也不触发 overflow。改成真的算
`NavigationBar` 顶边后，同一场景立刻报红。这条反向验证写进
[docs/V3.9-去重与页面测试.md](docs/V3.9-去重与页面测试.md)。

测试 **457 通过 / 1 跳过**。

## 3.8.0 — 2026-12-14

**复习页布局重构 · 收藏 · 加学新卡**

### 复习页：位置不再跟着文字跑

以前卡片高度随文字长短变，「显示答案 / 四档评分」贴在卡片下面，
于是每翻一张卡按钮就上下跳——手指记不住位置，连点两下会点到不同档位。

现在三样东西钉死（抽成 `ReviewStage`，单科与混合复习共用）：

- 答题区高度固定，**内容超了在卡片内滚动**
- 「显示答案 / 四档评分」占**同一块位置**互相替换
- 「第 N / M 张」移出卡片，钉在卡片下方右侧

卡片后面垫 2 张后卡，下沿各露 8dp，表示「后面还有卡」。
「显示答案」按钮按用户口径设成 **80% 不透明**，点后仍隐藏并换成四档。
「第 N / M 张」已移除（进度只在顶栏进度条体现）。
卡片下沿与导航栏之间留 **10dp** 缝（逐像素量准）。

顶栏换行从 `maxWidth < 420` 这个魔法阈值改成**按实测文字宽判定**：
优先同一行，真放不下才把筛选条整排落到第二行。

### 收藏（schema v7）

右上角飘带以前只是装饰，现在**可以点**：点了收藏，再点取消。
未收藏是浅填充 + 描边，已收藏是实心。

- `cards.starred`（**schema 6 → 7**，纯加列）
- 备份 **format 4 → 5**，旧包缺这列时恢复为未收藏
- 卡库标题右边加一颗星星，点了只看收藏
- **刻意不碰 due / state / notes.updated_at**：收藏是标记，不是「别让它到期」，
  也不是内容修改（后者会让同步互相覆盖）

### 「再学几张新卡」

以前今天的新卡额度用完就没辙了——而且新卡必须在开批时就被选中，
中途建卡进不了当前队列。结束页现在有「再学几张新卡」，可选 5 / 10 / 20。

**只放宽每日新卡上限，不放宽每日复习总闸**：后者是防止一天刷爆的那道闸，
不能由一次点击绕开。额度是一次性的，用完即清零。

### 其他

- 导航栏「复习」图标从 `style` 换成一本书（`auto_stories`）
- 混合复习页同步同一套布局

测试 **451 通过 / 1 跳过**。细节与未验证项见
[docs/V3.8-复习页布局与收藏.md](docs/V3.8-复习页布局与收藏.md)。

## 3.7.0 — 2026-12-14

**UI 掉帧：卡库滚动 raster 从 16.06ms 降到 3.95ms**（滚动段掉帧率 33.5% → 0.4%）

起因是「卡库一滚就涩」。查下来**不是 setState 与布局**：build p50 只有 1.0ms，
而 raster p50 是 **16.06ms**——正好顶着一帧预算 16.67ms，每帧都差一点。
真机实测（`--dart-define=frame_trace=true` + 逐帧 build/raster 采样）：

| | 基线 | 最终 |
|---|---|---|
| raster p50 | 16058 µs | **3946 µs** |
| raster p90 | 17884 µs | **5756 µs** |
| 滚动段掉帧率 | 33.5% | **0.4%** |

两处改动，**视觉零变化**：

- `PaperCard` 恒定包一层 `RepaintBoundary`：卡片内容在滚动时只是平移，
  包边界后框架复用上一次的光栅结果，不再每帧重跑高斯模糊
  （阴影半径 30/40 原样保留，没有为了帧率把卡片拍平）
- `PaperNoise` 从「每次 paint 画 200–2600 个小矩形」改成「整屏预渲染一次 +
  `RawImage`」：同一颗种子、同一密度，纹理逐点一致

顺带加了测量工具（默认关闭，`--dart-define=frame_trace=true` 才开）：
逐帧写外部存储的 `frames.txt`，带滚动场景 mark。
**不用 `dumpsys gfxinfo`**——Flutter 走自己的管线，那项永远读到 0；
也不走 logcat——这台机器的 logcat 会静默丢应用的 flutter 行。

细节与对照实验见 [docs/V3.7-掉帧优化.md](docs/V3.7-掉帧优化.md)。

## 3.6.0 — 2026-12-14

**模板字段拖拽排序**（契约 §2.9「字段列表可增删、可排序、可设类型」的最后一格）

- 模板编辑器每行左侧加拖拽把手，按住上下移动即改渲染顺序
- **顺序改、key 不改**：字段的存储键在加进来时就定下并跟着这一行走。
  若 key 仍按行号现算，把第 1 行拖到第 2 行就会把两个字段的 key 互换——
  等于把已存在卡片里两个字段的内容对调，比不能排序更糟
- 老模板的字段沿用原 key（编辑时内容不会丢），新字段取没被占用的 `fieldN`

## 3.2.0 — 2026-12-14

**音频：只做导入保留 + 播放**（契约 §2.12；明确不做录音 / 裁剪 / 变速 / TTS）

- 新增字段类型 `audio`，**内联在卡片里**：题干下方播放条 = 播放/暂停 + 进度 + 时长
- 四态：未播放 / 播放中 / 已播完（变 ↻ 重播）/ 加载失败（红字 + 点击重试）
- **同一时刻只播一条**：切到另一张卡时上一条自动停并复位（进程级单例持有唯一播放器）
- 离开页面即停：卡片销毁时释放播放器，退出复习页不会还在响
- 自动播放**默认关**，设置 · 学习参数 新增「正面音频自动播放」开关
- apkg：`[sound:xxx.mp3]` 不再整卡跳过，改为**解出音频**随卡导入；
  文字照常解析，音频写成「文字 + 音频」模板卡，音频字段只在导入时自动带
- 去重键带上音频引用：同文字不同音频是两张卡，不会被误判重复丢掉
- 备份 format 仍是 4：音频复用 v3.1 的 `media/`，不升格式，旧的 `.paperbak` 照旧能恢复

## 3.1.1 — 2026-12-14
## 3.1.1 — 2026-12-14

**图片字段 + 含图渲染 + 备份格式 4**（v3.1 后半）

- 新增字段类型 `image`：编辑器里可选图（相册），存 **相对引用** `media:<hash>.<ext>`，
  不存绝对路径——应用目录在升级/迁移后会变，存绝对路径等于把图弄丢
- 媒体落盘在应用私有目录的 `media/`，用**内容 hash** 命名：同一张图被多张卡引用只存一份
- **复制而非移动**：选择器给的临时文件随时会被系统清掉，用户的原图还在相册里
- 三处含图渲染统一走 `CardFieldsView`（复习页 / 卡片详情 / 卡库列表），
  列表用 44×44 缩略图，正文最大 40% 屏高；文件缺失显示「图片加载失败 · 点击重试」，不崩

**备份格式 4：本地导出改成 zip**

图片是独立文件，base64 塞进 JSON 会让包体膨胀 33%。现在导出的是 `.paperbak`（就是 zip）：

```
data.json     —— 与 format 3 结构完全一致
media/<name>  —— 图片原字节，名字与字段引用一一对应
manifest.txt  —— 明文写明格式与条目数
```

恢复侧两种都认：新包解 zip，旧包（format 2/3 的纯 JSON）照旧可恢复。
**图片不进同步**（同步仍只传 data.json 那一个加密文本）：跨设备同步过来的卡
引用不到图，会显示失败态——这是已确认的取舍，换来同步包体积不变。

**其他**

- apkg 导入：含媒体引用的卡被跳过时，如实报告「跳过 N 张」（原先固定写 0）
- 解压上限沿用导入侧规矩（单条目 50MB / 总量 200MB），并拒绝含 `..` 的路径穿越条目

**真机验证中修掉的三个 bug**

- 「以此为模板新建」**静默不落库**：复制时传 `id: 0` 却走 `update`，
  store 抛「模板不存在」被异步回调吞掉 —— 对话框关了、没提示、库里什么都没写
- 模板编辑器里**空名字段被静默丢掉**：界面上加的那一行保存后凭空消失
- 模板选择条把自定义模板挤成**一条橙弧**：横向滚动被 `Expanded` 裁切，改用 `Wrap` 换行

## 3.1.0 — 2026-12-14

**模板化编辑器**（v3.1 前半：模板系统与管理器；图片/含图渲染/备份格式 4 推到 3.1.1）

- 卡型切换条（三段固定）→ **模板选择条**：内置三个在前（带锁图标）、自定义在后，
  右侧「管理模板」入口
- 字段区按模板定义**动态渲染**；换模板时若会丢非空字段，先问「会丢掉 N 个字段的内容」
- 模板管理页：名称 + 字段数 + 在用卡数 + 内置/自定义；内置只读，
  只能「以此为模板新建」；有卡在用则**拒绝删除**（不是确认后强删）
- 存储复用 `app_settings`（键 `card_templates_json`），**不新增表**

**关键设计：卡片自带模板快照**

每张自定义模板卡的 `fields_json` 里存一份 `_template`。模板后来被改名或删除，
旧卡仍按建卡时的样子渲染——否则「删模板」等于删数据。
代价是每卡多几百字节。

**修复**

- `NoteModelType.fromWire` 遇未知类型**直接抛异常**：旧版本读到自定义模板卡会整库打不开
  （一条卡就能让列表崩）。改为降级成 `custom`
- 真机 bug：选了自定义模板，保存时却仍在校验 front/back，
  而这两个输入框根本没显示 → 提示「正面和背面都不能为空」，**永远存不进去**
- 自定义模板卡原先不进去重集合（只认 front/back/text/question），导入时会重复入库

## 3.0.4 — 2026-12-14

**修掉 v1 遗留的坏种子卡**

- 种子里有条「填助词」的题被写成 `basic` 卡，front 里直接带了字面的 `{}`，
  卡面上就显示成「「0」に適切な助詞を…」——真机截图里能看到
- 改成**真正的填空卡**：`{{c1::へ}}` 隐藏成横线，答案面揭示

**同时修掉「改种子定义没用」这件事**

`ensureSeeded` 在库非空时直接返回，所以已经播种过的库永远拿不到新定义。
新增 `repairLegacySeeds`（启动首帧后跑，幂等）：

- 把带字面 `{}` 的 basic 种子卡转成 cloze
- **已经转成 cloze 的种子卡也刷新文案** —— 少了这条，第一次修完再改文案，
  老库会永远停在旧句子上（真机就是这样卡在语法不通的旧句上的）
- 只动 `source='seed'`，用户自己写的卡绝不碰

**修复**

- 第一版修复**静默失效**：`LIKE '%{}%'` 写进 Dart 字符串后条件恒不匹配，
  函数返回 0 且无异常。改成先按 source 取回、在 Dart 侧判内容。
  加了无条件日志 `repairLegacySeeds -> N`，0 也看得见，
  否则分不清「没跑」和「跑了没匹配上」

## 3.0.3 — 2026-12-14

**启动时清理残留的复习会话**

- `runPostFirstFrameTasks` 里加一次 `closeAllActiveSessions`：把上次运行留下的
  `status=0` 会话结束掉并归还它占的额度
- 为什么需要：这些会话占着 `daily_counters.reserved_review`。正常结束会归还，
  但进程被杀、崩溃、或页面被 shell 保活后一直续租，预留就永远挂着。
  真机实测：deck 1 的 `reserved_review` 卡在 5，用户早就没在复习了
- 放在首帧之后，不进启动路径，失败只记诊断

**修复**

- 同一处清理第一次跑就把 `reserved_review` 减成了 **-5**：单科会话归还那条分支
  没有做下界保护，而有些会话行记的预留数比实际加过的多。
  两条分支统一改成 `MAX(0, ...)`。负数会让「今日剩余」虚高
  （剩余 = 上限 − 已用 − 预留），比不还对用户更糟

## 3.0.2 — 2026-12-14

**真机验证 v3.0.1 时抓到的三个 bug**（全部在混合复习里）

- **账本被清空导致额度永久挂死**：模式 B 把 `reviewReservedByDeck` 强行写成
  `{deckId: 0}`，落库成 `{"1":{"r":0,"n":0}}`。会话结束后无从知道该给哪一科还多少，
  真机上 deck 1 的 `reserved_review` 卡在 5 不动。
  修法：账本**永远如实记账**，「B 不占各科额度」改由新增的 `countersReserved` 标记表达
- **归还时把计数减成负数**：模式 B 从没往 `daily_counters` 加过预留，结束时却按账本去减。
  修法：`MAX(0, ...)` 并用 `countersReserved` 判断该不该减
- **结算页多算**：原来数「今天所有 review_logs」，真机显示 12 张而本次只评了 11 张
  （多出的是当天早些时候单科复习留下的）。修法：会话 id 经 `?s=` 传到结算页，
  按 `started_at` 之后评的卡统计

前两个的共同根因：把「借了多少」和「有没有真的写计数器」混成了一个字段。

**真机已验证通过**

- v5 → v6 迁移：`user_version` 6、新列就位、12 张卡与全部行数不变、
  `foreign_key_check` 空、`integrity_check` ok、残留的 active 会话行未导致失败
- 混合复习完整链路：总览入口 → 11 张跨两科 → 逐张评分 → 结算「11 张，来自 2 个科目」
- 新会话账本 `{"_counters":1,"1":{"r":5,"n":0},"2":{"r":6,"n":0}}`

## 3.0.1 — 2026-12-14

**多学科混合复习**（一次复习多个科目，全局按到期时间排序）

- 总览主行动下方、复习页空态各加一个入口；**≥2 个科目今天有到期卡才出现**，
  只有一科时整块不渲染（不给灰按钮——它会让人反复点）
- 四种配额模式用户自选（设置 → 学习参数 → 混合复习）：
  A 求和 / B 独立上限（默认 50，不占各科额度）/ C 不限 / D 按比例
- D 用最高均数法（D'Hondt）分配名额：某科额度富余但没卡时，名额回流给别的科目。
  若先按各科剩余额度截断再取整，D 会退化成 A，等于白设一个模式
- 会话页顶栏「混合复习（n 科目）」，卡片右上角显示科目名胶囊；
  某科用尽时提示「{科目} 已完成 · 队列继续走其它科目」
- 结算页「本次复习 n 张，来自 m 个科目」+ 各科目明细

**数据**

- schema 升到 **6**：`review_sessions.deck_id` 从 NOT NULL 外键改为**可空**，
  **NULL = 混合会话**；新增 `reserved_by_deck` 存按科目的预留拆分
- 契约原文写「约定 deck_id = 0 表示混合、避免迁移」，但该列是外键且
  `PRAGMA foreign_keys = ON`，插 0 直接 `FOREIGN KEY constraint failed`。已改为此方案
- `review_sessions` 不进备份，所以**包的格式内容没变**（format 仍是 3），
  只有 `backupSchemaVersion` 跟着 DB 到 6
- 统计口径**完全不变**：每张卡仍记在所属科目的日志里

**修复**

- 模式 B 若一个字都不写 `daily_counters`，总览「今日复习」就不动了——
  而契约同时要求「统计完全不变」。改为：`review_count` 照常累加，
  只是不预留、也不受该科 reviewPerDay 约束
- 混合会话结束时按 `reserved_review` 一个总数去减某一科，会让各科额度永久失衡；
  改成读 `reserved_by_deck` 逐科归还（结束 / 超时 / 强制关闭三条路径都走它）
- 「这一科有没有被预留」不能只看 key 存在：模式 B 写的是 `{"1":{"r":0,"n":0}}`，
  key 在但值是 0，硬减会把 `reserved_review` 减成负数

## 3.0.0 — 2026-12-14

**AI 对话记录管理**（v3 第一版；schema 仍是 5，无迁移）

- 长按消息气泡 → 复制 / 删除这条；删除是**物理** `DELETE`，会话仍是软删（`deleted_at`）
- 删除**延迟 5 秒写库**：撤销就是取消计时器，不需要恢复逻辑；到点或退页才落实
- 删用户提问时追问「它后面的回答要一起删吗」；一起删则两条绑成一批，共用一个撤销
- 会话列表左滑改为 `confirmDismiss` 弹确认框，不再一次手势就删掉
- 设置 · AI 新增「彻底清除 AI 对话」：事务内删会话 + 消息 + `scope='session'` 记忆，
  保留 global 记忆与草稿；确认需手输「删除」或 `delete`
- 「复制」做成真的 `Clipboard.setData`

**修复**

- 彻底清除对话框的 controller 由页面持有、`showDialog` 返回即 dispose，
  而关闭动画仍在重建 `TextField` → `A TextEditingController was used after being disposed`。
  抽成 `_PurgeDialog` 自行持有释放
- 同一对话框的 `Column` 无滚动容器，小屏/大字体下 `RenderFlex overflowed by 99637 pixels`，
  改 `SingleChildScrollView`
- `_SettingsFailedView` 渲染在 `MaterialApp` 之外，缺 `Directionality`/`Material`
  导致兜底页在真机上自己变成整屏红色错误页，已补祖先
- 撤销删除时误用 `_pendingDelete.clear()` 会连别的批次一起恢复（界面说撤销了、实际照删），
  改为只清本批 id
- `dispose()` 里读 `ref` 触发 Riverpod「unmounted 后使用 ref」断言，改为缓存 `_repo`

## 2.1.0 — 2026-12-13

**本地向量检索（AI 召回从关键词换成真语义）**
- 接入 `bge-small-zh-v1.5` int8（23.9MB，MIT）：模型随包分发，不联网
- 卡片向量存 `cards.embedding`，用 `embedding_model_version` 做版本失效
- 改卡只清版本不清字节，首帧后批量补齐（64/批），失败不影响复习
- 召回改向量 top-k（阈值 0.38），无命中/失败自动降级回关键词 + 标签
- 真机：加载 650ms、推理 12ms/条、召回 4/4 与 6/6

**无障碍与手势条**
- 底部内容留白改为按「手势条 + 悬浮底栏」实算（原来各页写死 150/96 且没算手势条）
- 「统计 ›」朗读改为「查看统计」，不再念箭头符号
- 近 30 天热力图整块给一句汇总描述，不再逐格念星期缩写
- manifest 开启 `enableOnBackInvokedCallback`，Android 14+ 返回手势带预览

**包体积**
- 只打 arm64-v8a：163.5MB → 67.0MB（libonnxruntime.so 三个 ABI 各打一份纯浪费）

**修复**
- ONNX 输入 dtype 用 int32 导致真机 `ORT_INVALID_ARGUMENT`，改 `Int64List`
- tokenizer 每个 token 遍历 21128 条词表反查字符串（已删除无用字段）
- `settingsProvider` 的 `Future.timeout` 留下悬空 Timer，改显式 Timer + Completer
- 「关于」页版本号硬编码 `1.0.0`
- AI 设置页仍写「向量检索留 v2.1」，已改为"已启用"
- `proguard-rules.pro` 从未被 gradle 引用（孤儿文件），已接上 `proguardFiles`

## 2.0.0 — 2026-12-13

v2。导航从四入口扩到五入口，新增总览与 AI 两页；AI 全部产出草稿、入库前由用户确认。

**导航与总览**
- 一级入口 4 → 5：总览 / 复习 / 卡库 / AI / 设置（手机默认「设置·AI·总览·复习·卡库」）
- 断点 640（底部导航 / 图标轨）与 1024（侧栏），侧栏 220dp、图标轨 88dp、正文上限 840dp
- `/overview`：今日进度、开始复习主行动、四格计数、未来 7 天到期、近 30 天热力、AI 建议
- 返回按钮默认隐藏、启动页可选（默认总览）

**复习**
- 四档评分改为**不带预计间隔**（有意设计：间隔数字会干扰「这张我到底记没记住」的判断）
- 卡型切换条（正反面 / 填空 / 选择）、填空横线渲染、主行动按钮 100%×56
- 评分按钮「良好」复用热力第 2 档色

**卡库**
- 列表 / 网格切换，网格 2/3/4 列按 780 / 560 阈值
- 六种操作：左右滑 148px（吸附 40）、长按 500ms 多选

**AI（新增）**
- 首页四宫格：解释这张卡 / 生成相似卡 / 从文本生成卡 / 查缺补漏
- 会话页：铺满视口、输入栏贴底、气泡、三点动画、停止、重试
- 会话列表：宽屏 ≥1024 常驻 280dp（平板档收窄 200dp），可关；关闭后任何宽度用抽屉
- 会话设置抽屉：提示词 / 会话记忆（可编辑、开关、删除）/ 会话类型 / 清理
- 云端 AI 默认 DeepSeek（`deepseek-flash`），厂商与模型名分开；密钥 AES-GCM + Keystore，不进库不进备份
- 本地检索召回（关键词 + 标签）与上下文预算裁剪，裁剪可见（「已省略 N 条」）
- AI 产出只进草稿箱：三种卡型、可编辑、勾选后批量入库

**数据**
- 备份 format 3 / schema 5：AI 四表进备份；WebDAV 密码与 `sync_device_id` **不进**备份
- 草稿卡型随备份往返保真（填空标记、选择题选项与正确项）

**首屏提速**
- 启动图与首帧同色（浅色 #EAE5DB / 深色 #1A1817），去掉启动期的白闪
- `runApp` 提前到设置读取之前，设置异步注入；未就绪时只画同色底、不建 router
- `backfillNoteUids` 从「打开数据库」移到首帧之后
- 真机冷启动 **620ms → 372ms**（中位约 510 → 391，−23%）

## 1.0.0 — 2026-12-12

首个 v1 版本。本地优先的学习复习 App：数据只存在本机 SQLite，不联网、不上传。

**复习**
- FSRS-6 调度（dart-fsrs 2.0.1，纯 Dart），四档评分 + 预计间隔预览，同日 Hard 钳制
- 会话进度、暂停/继续、埋到明天、leech 自动挂起
- 正反面 / 填空（cloze）/ 选择三种卡型

**内容管理**
- 科目（deck）与参数：目标记忆率、每日新卡/复习上限
- 卡库：搜索、标签筛选、批量移动/删除、回收站与恢复
- 标签管理：改名、合并、删除
- 卡片详情与复习历史时间线

**统计**
- 今日进度、连续天数、近 30 天复习量与正确率、未来 7 天到期、卡片状态分布

**同步（V1）**
- 三种介质：应用内同步文件、文件夹、WebDAV（坚果云实测可用）
- 口令加密：PBKDF2-HMAC-SHA256（21 万次）→ AES-256-GCM，冲突按 updated_at 较新者胜

**数据**
- 备份导出 / 合并式恢复（schema v1–v3 兼容）
- 首次启动引导、故障诊断页（debug）、无障碍字号（系统 × 应用相乘）

**适配**
- 手机 / 中屏（rail）/ 宽屏（侧栏）三档断点，内容宽度上限 840dp
