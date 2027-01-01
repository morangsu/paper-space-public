# 纸间 · PaperSpace

本地优先的学习复习 App，调度引擎为 FSRS-6（官方纯 Dart 包 `fsrs` 2.0.1）。当前版本 **3.27.0+37**（正式发布 v3.27.0；后续开发在 `pending`）。Android 单 module、单包名
`io.github.morangsu.paperspace`、显示名「纸间」、minSdk 24。

正式 APK 见 [GitHub Releases](https://github.com/morangsu/paper-space-public/releases/latest)（当前发布 v3.27.0 / 3.27.0+37，arm64-v8a，正式 release 签名；校验和随发布附件提供）。

> **v3.24.0（已发布）**：原生 `EditText` 手写输入；Azure TTS 默认语速省略 `<prosody>` 计费优化；同步安全加固（WebDAV 仅 HTTPS、Gitee Token 仅走请求头、KDF 参数上限收紧）；Kokoro 模型安装 staging + 回滚；CI 增加覆盖率门禁（`lib/**` 剔除生成代码 ≥65%）。
> **v3.24.1（已发布）**：发布后审查修复，见 [Bug 与安全检查](docs/Bug与安全检查-v3.24.md)（媒体路径穿越、HTML/CSV/SSML 注入、AI/Azure 端点校验、备份恢复排除键、未使用权限移除等）。
> **v3.25.0（已发布）**：刷题交互、AI 判分选择与主观题错题本；修复刷题横竖屏切换丢失进度、筛选题型练习后错题统计不即时刷新。
> **v3.26.0（已发布）**：刷题页新增 AI 快速回答悬浮窗、可拖动/缩放与本地缓存；新增复制本题；修复随机选项答案映射及缓存生命周期问题。
> **v3.27.0（已发布）**：单科与混合复习连续自动续批，不再每批跳结算页；修复开启启动自动同步时结算后续复习评分无效；学习参数编辑页支持切换科目。

## 功能概览（按版本分块）

- 29 条路由（design/handoff 的 14 条 + `/import` + `/trash` + `/stats` + `/card/:id/history` + `/tags`
  + `/onboarding` + `/error` + `/sync` + `/practice` 刷题模块 5 条）：复习、卡库、新建卡片、设置、科目管理、牌组详情、牌组参数、
  卡片详情、学习参数、外观、辅助功能、数据与隐私、关于、会话完成、导入、回收站、统计、复习历史、标签、
  首启引导、故障页、同步、刷题、刷题同步、FSRS 参数优化、朗读设置。
- **刷题模块（v3.20.0 新增，独立于 FSRS）**：导入 AI 预处理好的题库 JSON（文件/剪贴板，同名可合并/替换），
  支持断点续刷、答题卡（已答题可只读回看）、随机顺序、只练未做、按题型筛选、退出确认；
  单选/多选/判断/填空默认按标准答案自动判分；主观题与填空题可通过题库右上角 AI 按钮预先勾选、也可做题时逐题切换 AI 判分（主观题默认开、填空题默认关）；
  AI 不可用或关闭时可手动评分；主观题及启用 AI 判分的填空题低于 60% 进入主观/AI 错题本，提分后仅显示移出建议，支持手动/一键移出达标题目/多选移出；
  错题记录、筛选、重做本题/整批重做、移出错题本；按章节统计错误分布、CSV 导出章节统计/错题清单；
  题库页签支持全文搜索（题干/选项/解析/答案）、按章节与题型浏览、题号定位与单题练习；
  导入预览支持逐题编辑（五种题型）、移除、统一章节、去多余空白与题干去重；
  可导出浏览器打印版 HTML（练习卷/含答案解析，浏览器打印或另存为 PDF）；
  支持导出题库 JSON、导出/恢复刷题备份（主数据文件带 `.bak` 回退）。v3.20–v3.21 数据存应用支持目录
  `practice_v1.json`；v3.22 起迁移到独立 `practice.sqlite`（旧 JSON 保留作迁移来源），
  不写入 `notes`/`cards`/`review_logs`。题库格式见 `docs/刷题模块-题库格式.md` 与 `docs/题库完整格式要求.md`。
- **刷题入口扩展（v3.21.0）**：总览无到期卡片、复习页空状态、单科/混合复习结算页新增「去刷题」；
  平板侧栏 / 宽屏 rail 新增「刷题」；支持从其他应用分享/打开 JSON 题库直接进导入预览；
  Android 桌面长按图标提供「打开刷题题库」「继续上次刷题练习」快捷方式。
- **刷题 SQLite、选项随机与独立同步（v3.22.0）**：刷题数据迁到独立 `practice.sqlite`
  （首次启动从旧 `practice_v1.json` 幂等迁移，旧文件保留）；选项随机默认开、跨重启记住，
  练习页开关与复习选择题共用，跳过「以上都对/都不对」类选项，当前反馈按显示顺序而
  历史/错题本/CSV/打印仍用原始字母；新增 `/practice/sync` 独立同步页与 `paper_space.practice` 包，
  使用独立的 WebDAV/GitHub/Gitee/文件夹配置和独立口令，逐行 LWW + 墓碑合并且不触碰 FSRS。
  同步协议 v3 只同步题目纯文本（**不同步图片等媒体**）与可选作答进度（统计/错题本，可在同步页关闭），
  支持增量包（对端确认后才发差异，缺基线回退全量）、启动后自动同步一次（开关与口令独立保存，
  每次 App 运行只执行一次；检测到进行中的复习会话时跳过合并；失败不阻断首屏；未开自动同步时
  启动只做一次安全存储闸门，不打开刷题库）、同机调用串行化，
  以及口令轮换（合并后清理远端旧口令刷题包并写入新包）。两台不同设备同时同步时按确定性合并收敛，
  不会静默覆盖对方新增题库。真实 WebDAV / GitHub / Gitee 同步与轮换已用临时账号经桌面 harness 验证；
  细节与未验证项见 `docs/刷题同步与选项随机.md`。
- **同步加密加固（v3.23.0）**：新同步包改用 Argon2id（64 MiB / 3 次 / 4 并行，
  16 字节随机 salt → 32 字节密钥）派生 AES-256-GCM 密钥，信封版本 3；旧 PBKDF2 包仍可读取，
  旧版 App 无法解新包（两台设备需一起升级）。同步页/刷题同步页新增「生成随机口令」（128 位）
  与复制按钮，口令轮换对话框也可生成；复用已有 `cryptography` 2.9.0 Argon2id。
- **刷题模拟考与薄弱分析（v3.23.0）**：题库页新增「模拟考（限时组卷）」——按当前章节
  范围抽客观题，支持题量 10/20/30/50/全部、限时 10/20/30/45/60 分钟或「不限时」、随机抽题；
  考试中不即时显示答案，支持答题卡、上一题/下一题、倒计时（≤60 秒变红）、到点自动交卷；
  作答与题号自动保存（独立 `activeExam`，不覆盖普通刷题断点），退出保留进度且计时不暂停；
  交卷二次确认后一次保存内判分、更新每题统计（未作答按答错）、写考试记录（最多 50 条）并清空会话；
  成绩页显示得分率/答对/答错/未作答、章节表现与错题回顾，题库页显示未完成模拟考和最近 3 条记录。
  另新增错题弱点分类（反复错/回生/易忘/新错/偶错，按本机作答统计确定性判断），题库页显示薄弱分布，
  点类型胶囊按 `weak` 参数只练该类错题。模拟考会话与记录不进入刷题同步包 v3；规则与边界见
  `docs/刷题模拟考与薄弱分析.md`。
- **FSRS 自定义权重与实验性优化器（v3.23.0）**：学习参数页新增「FSRS 参数（高级）」——
  导入/复制/恢复默认 21 个 FSRS-6 权重（JSON 数组或分隔文本，按现有 `fsrs` 2.0.1 上下界校验），
  写入 `DeckConfig.fsrsParameters`（`config_json.fsrs_parameters`，schema 3；旧 schema 1/2 可读），
  `FsrsV6Engine` 按自定义权重计算 initial/review/decay/intervalFor，默认仍是 `fsrs` 2.0.1 默认权重。
  新增实验性优化器页 `/deck/:id/fsrs`：用 `fsrs_dart 0.3.0`（官方 `fsrs-rs 7.0.0` FFI）读取本牌组（含子科目）
  有效复习日志，按相邻 `reviewed_at` 真实时间差映射训练样本；至少 300 个 item 才训练，
  训练后 log loss 需至少降低 0.001 且 21 个参数通过校验才允许应用；展示当前/训练后评估、参数与
  「S=7天、D=5」间隔预览，确认后写入，返回学习参数页可撤销上次应用；样本不足或未改善时只读。
  原生库约 0.54MB（APK 约 83.6MB），构建时下载预编译库并 SHA-256 校验；规则与边界见
  `docs/FSRS参数优化.md` 与 `docs/FSRS参数优化-spike报告.md`。
- **TTS 朗读（v3.23.0）**：设置新增「朗读与听写」（`/settings/tts`），支持系统语音
  （`flutter_tts`）、Azure 在线（`flutter_azure_tts`，用户自带 Key/Region，Key 存安全存储）与 Kokoro 离线（`sherpa_onnx`）。
  Edge 在线引擎因 LGPL-3.0-or-later 与上游服务风险已移除。复习页/混合复习页可手动朗读当前面，
  也可按设置自动朗读正面/答案；朗读与现有卡片音频共用 AudioPlayback owner，同一时刻只发一种声音。
  Kokoro 模型不随 APK 打包，只在用户点击下载或导入后安装：下载按「自定义 https 镜像 → 内置镜像（gh-proxy.com /
  ghproxy.net / gh-proxy.org）→ 官方 GitHub 最后回退」，也可本地导入；所有来源都必须通过固定 SHA-256
  （`kokoro-int8-multi-lang-v1_1`，147,052,523 字节，解压约 215MB）；默认不下载、不把境外直连当可靠路径。
  云端文本会发送到 Microsoft，必须显式同意。复习页与混合复习页支持普通/默写/听写：默写看题面输入答案，
  听写听语音输入（支持重播/慢速），核对后仍由用户四档评分；没有文字答案的卡退回普通模式。
  全局默认在「朗读与听写」设置，各科目可在「学习参数」覆盖，复习页底部「全局/普通/默写/听写」胶囊可一键切换当前科目。
  Azure 设置支持「保存并测试连接」；合成音频缓存上限 64MB；Kokoro 下载显示进度百分比与红色错误提示，支持取消、断点续传和约 400MB 空间预检。
  详见 `docs/TTS朗读与模型下载.md`；需要人听的步骤见 `docs/发布前验证与人工听辨清单.md` §3。v3.23.0 正式 release 构建约 92.3MB（96,828,415 字节，SHA-256 `b624d382…`）。自 2026-12-19 起功能设计冻结，发布收口期只修 Bug/安全/兼容/文档，见 [设计冻结声明](docs/设计冻结-v3.23.md)。
- 复习闭环：取卡（事务内预留 + 会话租约）→ 显示答案（题目不位移）→ 四档评分 → 计数器/日志/卡片同事务写入
  → 有下一批直接在当前页续上（单科/混合一致）；无下一批或主动结束才进入会话结算页。
- FSRS-6 封装层 `FsrsV6Engine`：固定 `enableFuzzing: false`，并补「同日 Hard 不降低 stability」以对齐
  py-fsrs 6.3.4 / fsrs-rs 7.0.0。
- 数据层：完整 §5 Drift schema（notes→cards 派生、daily_counters 预留列、review_sessions 租约、软删除墓碑、
  typed DeckConfig）+ 新增 `app_settings` 表。
- 导入：Anki `.apkg`（`anki2`/`anki21`/`anki21b`、schema 11 与 18）、CSV 与 Markdown/Obsidian 问答（`.md`/`.markdown`）；
  导入页可选择任意科目（含子科目）作为目标；Markdown 支持单行 `问题::答案` 与 `Q:/A:`、`问题：/答案：` 块；HTML 清洗 → NFC → 空白折叠 →
  大小写折叠 → SHA-256 去重；预览含警告与逐条跳过原因；写库分批事务。
- 导出：带 manifest 的 v2 JSON 备份包，经系统分享。
- **恢复（M1b）**：合并式恢复——同名科目合并、全链路 ID 重映射、按 §6.3 去重跳过、复习日志重映射
  （缺失映射置 NULL 归档）、计数器按 §10.2 取 max 且预留归零、恢复前归还本地 active 会话预留；
  兼容 M1a 的 v1 备份文件。全程单事务 + 预览/报告。
- **标签过滤（M1b）**：卡库页按标签多选筛选（「与」语义），候选来自当前科目聚合，与文本搜索叠加。
- **回收站（M1b）**：`/trash` 列出软删除的科目与笔记，支持批量恢复、彻底删除（默认保留日志并把
  `review_logs.card_id` 置 NULL，勾选则连带删除日志；科目物理删一并清理会话与计数器）。
- **填空卡（M1c）**：`basic + cloze` 卡型。`{{cN::答案}}` / `{{cN::答案::提示}}`，每个唯一编号派生一张卡
  （`ord = N`），同号多次一起隐藏；编辑器支持「挖空选中文字」与派生张数预览；复习/详情正面隐藏目标空、
  背面高亮；删任一张填空卡 = 整条笔记进回收站；编辑按新文本重派生（保留 ord 对得上的 FSRS 状态、
  复活已软删行）；apkg 的 cloze 模型可直接导入；`choice` 仍未启用。
- **统计（M1c）**：`/stats`（卡库右上图标、设置 →「数据与隐私」两个入口）。今日已复习/限额与正确率、
  30 天复习量堆叠柱、30 天正确率折线与记忆率、连续复习天数、未来 7 天到期、卡片状态分布；
  可按「当前科目 / 全部科目」切换（全部科目时限额显示 —）。图表自绘，未加依赖。
- **选择题（M1c 追加）**：`basic + cloze + choice`。题干 + 2–6 个选项 + 单选正确答案（`answer` 为下标）；
  复习时选项直接可点，选中后标出对错并预选「答对→良好 / 答错→重来」（四档仍可手动改）；
  编辑更新仍是一张卡、保留 FSRS；去重键按题干 + 选项序列。
- **标签管理（M1c 追加）**：`/tags`（卡库右上入口）。当前科目的标签按使用量排序，显示「笔记数 / 卡片数」；
  支持重命名（改成已有名字即合并去重）与删除（只移除标签、不删卡）；单事务 `json_each + json_group_array`。
- **跨科目移动（M1c 追加）**：卡片详情「移动到科目」。按 §5.5 单事务同步 `notes.deck_id` 与 `cards.deck_id`
  （cloze 多卡一起走）；目标缺失、同科目、同内容、来源科目有活跃会话都会拒绝，并会先清理租约过期的僵尸会话。
- **首启引导（M1c 追加）**：`/onboarding` 四页；首次启动自动进入（`app_settings.onboarding_done` +
  go_router redirect），可跳过；设置 →「关于」可重看（`?replay=1`）。
- **bury / leech（M1c 追加，schema v2）**：`cards` 新增 `buried_until`、`leech` 两列（首次真实迁移）。
  评分后自动埋藏同笔记兄弟卡（开关默认开，次日本地 0 点自动解除），复习页/详情可手动埋藏与解除；
  `lapses` 达阈值（默认 8）永久标记 leech，按配置挂起或只标记，详情可清除。备份 `schema_version` 升 2，兼容 1。
- **复习历史（M1c 追加）**：`/card/:id/history`（卡片详情右上入口）。顶部汇总复习次数、遗忘率、
  当前 S/D、上次复习；时间线按最近在前列出每次评分的四档、状态迁移、本次间隔、S/D after、用时与 elapsed；
  超过 200 条截断并提示。只读，不改 schema。
- **故障页（M1c 追加）**：`/error` + 未知路由兜底。主消息/详情/重试、可复制的**脱敏**诊断信息、
  内存里的最近错误列表；main 装 `FlutterError.onError` 与 `PlatformDispatcher.onError` 钩子（不落盘、
  不含卡片正文），release 下把渲染失败的灰块换成友好占位。
- **双向同步（M1c 追加，schema v3）**：`/sync`（设置 →「同步」）。口令加密的同步包
  （PBKDF2-HMAC-SHA256 21 万次 → AES-256-GCM，明文头只放设备/时间/行数），介质用 App 内的
  `SyncProvider` 抽象：Android/iOS 走 SAF 选文件，桌面/测试走文件夹，WebDAV 以后接同一接口。
  合并按「较新者胜」：笔记按 `updated_at`、卡片 FSRS 按 reps/last_review、日志去重、计数器取 max；
  跨设备认同一篇笔记靠新增的 `notes.uid`（UUID v4，打开库时自动补齐）。
  介质三种：同步文件（SAF，逐次选文件）、同步文件夹（应用专属目录，路径可复制）、WebDAV
  （坚果云/Nextcloud，Basic Auth，账号只存本机）。

## 目录

```
lib/
├── app/                 # MaterialApp.router、go_router、响应式外壳（底部导航 / 88px 轨道 / 220px 侧栏）
├── core/
│   ├── app_version.dart # 构建注入的版本号（FLUTTER_BUILD_NAME/NUMBER）
│   ├── clock.dart       # Clock 注入（UTC）
│   ├── format.dart      # 本地日历日、间隔标签
│   ├── strings.dart     # AppStrings 文案常量（V1 单语）
│   ├── providers.dart   # Riverpod 依赖注入与控制器
│   ├── db/              # Drift 表结构、数据库、迁移、索引
│   └── theme/           # 设计令牌（v1 原型 CSS 逐值）、ThemeData、通用组件
└── features/
    ├── overview/        # 总览页（v2）
    ├── ai/              # AI 四宫格、会话、草稿、上下文召回（v2）
    ├── stats/           # 统计（30 天复习量/正确率、连续天数等）
    ├── sync/            # 同步：加密包、合并、文件夹/SAF/WebDAV
    ├── ocr/             # 拍照 OCR（v3.4）
    ├── tags/            # 标签管理
    ├── trash/           # 回收站
    ├── error/           # 故障页与内存诊断环
    ├── onboarding/      # 首启引导
    ├── review/          # FsrsEngine 抽象 + V6 封装、取卡决策、会话租约、复习页、会话页
    ├── cards/           # note/card 实体、去重管线、卡库、编辑器、卡片详情
    ├── decks/           # Deck 即科目、科目列表/详情/参数页
    ├── import/          # CSV / apkg 解析、导入编排、导入预览页
    ├── tts/             # 系统/Azure/Kokoro 朗读、设置、模型按需下载
    └── settings/        # 设置各页、应用设置、种子数据、导出
```

## 开发命令

```bash
flutter pub get
dart run build_runner build          # 修改 lib/core/db/tables.dart 后需要重跑
flutter analyze      # 目标：No issues found（本机 2026-12-15 实跑通过，建议带 --no-pub 避免改 pubspec.lock）
flutter test --no-pub # 880 通过 / 4 跳过（跳过的是真实 WebDAV / GitHub / Gitee / 主数据同步 live 用例，需对应 SYNC_* 环境变量）
flutter run                          # 需要已连接的设备/模拟器
```

Gradle 仓库配置为「阿里云/腾讯镜像 → storage.googleapis.com/download.flutter.io」并在末尾保留官方源兜底；
在 `dl.google.com` 不可达的网络环境下仍可构建。


## 发版（release）

- 当前正式 APK：<https://github.com/morangsu/paper-space-public/releases/latest>（`v3.27.0` / `3.27.0+37`，arm64-v8a，正式 release 签名；具体大小、SHA-256 与校验文件见该 Release 附件）。
- **自动发布**：在 `pending` 更新 `pubspec.yaml` 与 `CHANGELOG.md`（`## X.Y.Z — YYYY-MM-DD` 小节）→ `pending → main` PR 通过全部必需检查并合并 → 在 `main` 打 tag 并推送：

```bash
git tag -a vX.Y.Z -m "vX.Y.Z"
git push origin vX.Y.Z
```

  `Release` workflow 使用 environment `release` 中的加密签名 Secrets，自动构建正式签名 APK、运行 `tool/verify_release_apk.py` 校验并生成 `.sha256` / `release-manifest.json`，随后创建或更新 GitHub Release。完整流程、Secrets 名称与校验项见 [仓库安全与发布自动化](docs/仓库安全与发布自动化.md)。
- 本地重新构建：

```bash
bash tool/init_release_keystore.sh     # 仅首次：生成仓库外的 keystore + android/key.properties
export PUB_HOSTED_URL=https://pub.flutter-io.cn
flutter build apk --release --no-pub   # 产物 build/app/outputs/flutter-apk/app-release.apk
python3 tool/verify_release_apk.py build/app/outputs/flutter-apk/app-release.apk --tag vX.Y.Z --out-dir dist
```

签名材料都在仓库外（`../.secrets/paper_space/`）；`android/key.properties`、`*.jks` 已 gitignore，
缺少它们时自动回退 debug 签名，保证 clone 下来即可 `flutter run`。
PR 的 `build-release-apk` 使用 debug 签名回退，仅作编译校验；对外发布的 APK 只能由 `release.yml` 使用正式 release keystore 签名并通过 `tool/verify_release_apk.py` 校验（证书、版本、SDK、ABI、权限与 `allowBackup`）。
当前 `pending` 交接与未验证项见 `docs/交接-v3.24.md`；v3.23 发布记录见 `docs/交接-v3.23.md`，v3.22.0 发布清单见 `docs/交接-v3.22.md`，更早的版本级发布说明见 `docs/交接-v3.21.md`、`docs/V1-发布说明.md` 与 `CHANGELOG.md`。

## 分支与 CI

- `main`：稳定支。**只接受来自同仓库 `pending` 的 PR 合并**，已启用分支保护（`enforce_admins=true`）：要求分支与 `main` 最新提交同步、通过四个必需检查并解决全部讨论；禁止 force push 与删除分支。`v*` tag 由 `protect-release-tags` ruleset 禁止移动/删除。
- `pending`：日常开发支。改动先提交到这里，CI 绿了再开 PR 合回 `main`。
- `ci.yml`：
  - push 到 `main`/`pending`（仅文档/说明改动不触发）：`analyze-and-test`（Python 工具语法检查 + `flutter analyze` + 带覆盖率的 `flutter test` + `tool/check_coverage.py` ≥65% 门禁，当前 839 通过 / 4 跳过）；
  - 目标为 `main` 的 PR 不设路径过滤，运行 `analyze-and-test`、`build-release-apk`（release 编译校验，回退 debug 签名）与 `dependency-review`（高危依赖漏洞失败）；
  - 手动 `workflow_dispatch`：`analyze-and-test` + `build-release-apk`。
- `guard-main.yml`：在 PR（目标 `main`）与 push `main` 两处校验来源必须是**同仓库** `pending` 分支，否则失败；PR 阶段即作为必需检查阻止违规合并。
- `release.yml`：推送 `vX.Y.Z` tag 自动构建正式签名 APK、校验并发布 GitHub Release；`workflow_dispatch` 默认 `dry_run=true` 只复验不发布。
- 必需检查：`analyze-and-test`、`build-release-apk`、`dependency-review`、`guard-main`。Actions 固定 commit SHA，由 Dependabot 每周更新。

日常流程：

```bash
git switch pending
# ... 改动、提交 ...
git push origin pending     # CI：analyze + test（PR 才跑 release build）
# 绿了以后在 GitHub 开 PR：pending → main，再合并
git switch main && git pull --ff-only
```

## 文档

> 下列带 `../` 的设计资料为作者本地文档，不随本仓库分发；本仓库内可读的实现与验收记录见 `docs/`。

- 数据格式规范：[题库完整格式要求](docs/题库完整格式要求.md)、[复习库完整格式要求](docs/复习库完整格式要求.md)
- 导入：[Markdown / Obsidian 导入说明](docs/Markdown导入说明.md)
- 刷题功能：[刷题模拟考与薄弱分析](docs/刷题模拟考与薄弱分析.md)、[刷题同步与选项随机](docs/刷题同步与选项随机.md)
- 发布前验证：[发布前验证与人工听辨清单](docs/发布前验证与人工听辨清单.md)、[Bug 检查记录](docs/Bug检查记录-v3.23.md)
- 发布收口：[设计冻结声明](docs/设计冻结-v3.23.md)
- 仓库治理与发布：[仓库安全与发布自动化](docs/仓库安全与发布自动化.md)、[公开仓库发布准备](docs/公开仓库发布准备.md)
- 当前开发与加固：[v3.24 交接](docs/交接-v3.24.md)、[软件成熟度评估（v3.24）](docs/软件成熟度评估-v3.24.md)
- 发布后审查：[Bug 与安全检查（v3.24）](docs/Bug与安全检查-v3.24.md)
- FSRS 参数：[FSRS 参数优化（自定义权重与实验性优化器）](docs/FSRS参数优化.md)、[spike 报告](docs/FSRS参数优化-spike报告.md)
- 设计文档：`../学习复习App-技术设计文档.md`（末尾「附录 A：M1a 落地记录」记录本轮落地差异）
- 视觉真相源：`../design/prototypes/v1/index.html`（frozen-verified，14/14）
- FSRS 实测与门禁：`../docs/spike/fsrs6-dart.md`、`../docs/spike/fixtures/`
- 实现报告：`docs/M1a-实现报告.md`、`docs/M1b-实现报告.md`、`docs/M1c-实现报告.md`
- 真机验收与基线：`docs/M1c-验收记录-真机.md`（截图在 `.shots/device/`、平板断点 `.shots/tablet-rail/` 与 `.shots/tablet-sidebar/`，已 gitignore）
- 实机验收（AVD）：`docs/M1b-验收记录.md`（截图在 `.shots/`，已 gitignore）
- 设计文档附录：附录 A（M1a）、附录 B（M1b）、附录 C（/stats + cloze）、附录 D（复习历史）、
  附录 E（choice）、附录 F（标签管理 + 跨科目移动）、附录 G（/onboarding + bury/leech）、
  附录 H（/error 故障页与诊断环）、附录 I（/sync 双向同步 + schema v3）、附录 J（同步介质扩展：文件夹 + WebDAV）、
  附录 K（真机验收与性能基线）

## 许可证

本项目代码以 **MIT** 许可证发布，见 [LICENSE](LICENSE)。
随应用分发的第三方模型、二进制与 Flutter/Dart 依赖的许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)；
不包含在仓库中的模型与第三方组件的免责声明以其上游许可证为准。

本项目当前不包含 LGPL/AGPL 依赖。Edge 在线朗读因 LGPL-3.0-or-later 与上游服务风险已移除；
历史复核与决策记录见 [docs/LGPL合规复核.md](docs/LGPL合规复核.md)。应用内「设置 → 关于 → 查看开源许可」可查看剩余依赖的许可文本。

## 当前已知未验证项 / 适用边界（2026-12-19）

1. **设备覆盖有限**：真机只验证过 vivo V2148A（Android 13）与华为 DBY-W09（Android 12），另有 AVD Pixel8_API36；未验证 predictive back、手势条安全区；API 24–25 的低版本启动图标回退未单独真机验证。**设备矩阵扩展（其他厂商 ROM / Android 14–16）已明确放弃**：从现在和以后都不再排期、不作为发布门槛。
2. **同步**：主数据（FSRS）启动自动同步已用 vivo V2148A 与华为 DBY-W09 经 WebDAV 实测：手动合并 1024 卡、冷启动自动同步合并复习日志并双方上传；平板启动日志出现一次 `SyncIoException`，但数据已合并并上传，列为待观察。Argon2id 真机生产参数计时：华为平板封包 4458 ms / 解封 3533 ms（1000 字节载荷）。旧版互通尝试未完成（旧版 v3.22.0 启动自动同步报 `SyncIoException`，UI 自动化无法触发手动合并），按用户指示放弃，不再作为发布门槛。刷题 v3 已用真实 WebDAV/GitHub/Gitee 临时账号经桌面 harness 验证，并已用手机与平板经 WebDAV 完成真实双机回归；手机端 v3 启动自动同步已通过文件夹介质真机复测；4 个 live 同步测试默认跳过（需要 `SYNC_*` 凭据），本轮已用临时私有仓库与 WebDAV 实测通过并清理测试文件。刷题口令轮换已实现，主数据口令轮换仍为原有手动流程。**v3.24 加固**：WebDAV 只接受 HTTPS（本机回环地址除外），拒绝非 HTTPS 和跨站 PROPFIND href；Gitee Token 只走 `Authorization: Bearer`，不再进 URL 查询参数或请求体；KDF 只接受当前生产范围（Argon2id 64 MiB / 3 次 / 4 并行，PBKDF2 210000 次），拒绝远端放大；旧 HTTP 配置需用户改回 HTTPS。
3. **OCR**：低置信度 partial 黄底分支只在单测覆盖，未用低置信度样本真机触发；OCR 冷/热耗时未单独量化；真实纸面拍照的识别质量未系统评测。
4. **语义检索 / 大规模数据**：真实 bge 5000 卡真机 golden top1/top5 = 22/25，仍有固定漏召回；首次 5000 卡向量补齐约 66–116 秒；`probeClusters` 调参对语料敏感，回归下限为 18/25。统计在万级 `review_logs` 下的耗时尚未单独验证。
5. **导入**：真实 Anki 导出的 cloze apkg 端到端导入目前只有合成 collection 测试，未做真实 apkg 回归。
6. **依赖迁移**：已移除 EOL 的 `sqlite3_flutter_libs`；`flutter_local_notifications` 已升 23.2.0 并设置 `compileSdk 37`；Android 已启用 AGP Built-in Kotlin 与 `android.newDsl=true`，`flutter_tts`、`rusto_flutter`、`flutter_onnxruntime`、`audioplayers_android`、`flutter_azure_tts` 使用 `third_party/` 本地补丁（前三个上游尚未迁移；audioplayers_android 移除旧 JUnit5 Gradle 插件；flutter_azure_tts 为默认语速省略 `<prosody>` 计费优化，见 `third_party/README.md`）。ONNX Runtime 相关版本已钉死并有补丁残留校验。细节与回退见 `docs/技术债清理.md`。
7. **发布与签名**：GitHub Release 的 APK 使用正式 release keystore（证书 SHA-256 `25b3dbfc…`）；CI 的 `build-release-apk` 仅以 debug 签名回退做编译校验，不产出对外发布包。v3.20.0 / v3.21.0 正式包曾覆盖安装到手机与平板；v3.22.0 发布验证见 `docs/交接-v3.22.md`。
8. **用户明确排除**：跨时区/夏令时（中国统一 UTC+8）、小米 ROM（无设备）、TalkBack 全流程、其他厂商 ROM / Android 14–16 设备矩阵扩展（长期放弃，不作为发布门槛）。
9. **真机性能基线**：评分事务 P95 14.79 ms、取卡 P95 13.53 ms、日配额 P95 2.05 ms、引擎单次 <0.01 ms（2026-12-12 profile，`integration_test/perf_test.dart`）。
10. **刷题模块**：AI 主观题真机调用与剪贴板导入真机路径未验证；题库/统计已迁移到独立 `practice.sqlite`（旧 JSON 保留作迁移来源）；打印/PDF 通过浏览器打印版 HTML 实现，未做原生 PDF；平板已完成刷题入口渲染验证，但未做完整 UI 走查。刷题同步 v3 只同步纯文本题目，图片等媒体始终留在本机；旧 v1/v2 包不兼容，两台设备须同版本；上一版留下的远端 `practice_asset.*.b64` 不自动回收，也不参与新协议；未完成断点 `active_session` 仍不同步。v3.23.0 的模拟考与薄弱分析通过主机单测/组件测试、本地 release 构建校验与 vivo 启动冒烟（831 通过 / 4 跳过，APK 92.3MB）；未做真机布局/计时恢复；模拟考只收客观题，考试会话与记录为本机数据、不进入同步包，未实现分数预测与跨设备同步。
11. **FSRS 参数**：自定义权重导入/导出/恢复默认、优化器页与撤销流程通过主机单测/组件测试（831 通过 / 4 跳过）与本地 release 构建；vivo V2148A 仅做同签名覆盖安装与启动冒烟（数据保留，手机无科目/复习日志，未走真机 UI 全流程）；真实用户数据的优化收益未验证，样本门槛 300/改善门槛 0.001 为保守起点；本地评估为同一训练样本上的 log loss，非独立留出集；优化器原生库来自 GitHub Release 预编译产物（SHA-256 校验，失败回退 Rust 编译），CI Linux（Ubuntu）下载/运行已通过 run `50425872200`；撤销仅在停留学习参数页时有效；旧版 App 读取 schema 3 配置会回退默认。
12. **TTS 朗读**：系统语音、Azure、Kokoro 离线三引擎设置与朗读链路已实现（839 通过 / 4 跳过，release APK 96,893,915 字节）；Edge 在线引擎因 LGPL-3.0-or-later 与上游服务风险已移除，旧 `tts_engine=edge` 回退系统语音。默认关闭，云端需用户显式同意；Azure 支持「保存并测试连接」，合成音频缓存上限 64MB。复习页与混合复习页新增普通/默写/听写：默写看题面输入答案，听写听语音输入并支持重播/慢速，核对后仍由用户四档评分；没有文字答案的卡退回普通模式。全局默认在「朗读与听写」设置，各科目可在「学习参数」覆盖，复习页底部「全局/普通/默写/听写」胶囊一键切换当前科目（混合页按当前卡所属科目）。vivo V2148A 已验证系统语音试听无错误、Kokoro 模型下载与解压安装（修复解压阻塞主线程后）、中文/英文试听合成（生成 WAV 缓存）、默写模式真机 UI 冒烟（切模式→输入答案→核对正确→出现四档评分）；用户已人工听辨系统语音、Azure、Kokoro 中文/英文、复习自动朗读与听写（Azure）通过；Azure 真实合成与 1.5× 变速已由用户/真机验证通过；模型导入的 FilePicker UI 未做真机走查；听写模式的真实 TTS 播报/键盘遮挡未做真机人工走查；华为平板已安装 3.24.1+34 并冷启动通过。构建期需对 `sherpa_onnx` 与 `flutter_onnxruntime` 的 ONNX Runtime 符号版本做对齐，升级任一依赖后必须复测，详见 `docs/TTS朗读与模型下载.md`。
