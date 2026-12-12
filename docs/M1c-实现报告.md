# M1c 实现报告（/stats + cloze 卡型）

> 日期：2026-12-11。范围为用户确认的「全按推荐」七项：统计当前科目 + 全部科目切换、自绘图表、双入口、
> cloze 保存重派生、不做 bury、apkg 导入 cloze、只启用 basic + cloze。

## 1. 交付内容

| 能力 | 入口 | 关键文件 |
|---|---|---|
| 统计页（今日/近 30 天/连续天数/到期/状态分布） | `/stats`；卡库右上柱状图标；设置 →「数据与隐私」→「打开统计」 | `lib/features/stats/stats_repository.dart`、`stats_page.dart` |
| 填空卡（解析/派生/编辑/渲染/导入） | 编辑器的「正反面 / 填空」切换 | `lib/features/cards/cloze.dart`、`cloze_view.dart`、`card_repository_impl.dart` |

- 路由从 16 条增到 **17 条**（新增 `/stats`，无底部导航，返回卡库）。
- **没有改 schema**：`notes.model_type`、`cards.ord` 与部分唯一索引在 M1a 已就位，无迁移、无版本号变化。
- 备份格式仍为 v2，行级拷贝透传 `model_type` / `ord`；恢复的去重键对填空卡改用展开文本，避免两条不同填空都算空 front/back 而互相判重。

## 2. cloze 语义（实现细则）

- 语法：`{{cN::答案}}`、`{{cN::答案::提示}}`；同一 `cN` 可重复出现，同卡一起隐藏/揭示；`ord = N` 原值，不重排 0..n。
- 报错：缺少 `}}`、空答案、没有挖空、非法标记、**嵌套挖空**（明确不支持）→ `ClozeParseException`，编辑器就地提示，导入记为跳过。
- 派生：`createClozeNote` 单事务写 note + 每个唯一 cN 一张 card；若存在同 `(note_id, ord)` 的已软删行则**复活原行**（清 `deleted_at`、状态回 New），不堆墓碑。
- 编辑重派生（`updateClozeNote`）：文本重解析后，ord 对得上的卡**保留 FSRS 状态**；消失的 ord 软删对应卡；新增的 ord 复活/新建。
- 删除：删任一张填空卡 = 整条笔记（含兄弟卡）进回收站，日志保留；详情页对填空卡显示「删除这条填空笔记？」。
- 渲染（复习页/详情页共用 `ClozeAwareText`）：正面隐藏目标空（有提示显示 `[提示]`，否则 `[...]`），其余空显示答案；背面全部显示并以珊瑚色底高亮目标空。
- 兄弟卡不 bury（按设计文档留给 V1.1），只按 ord 排序。
- 编辑器：选中文字点「挖空选中文字」自动包成 `{{cN::}}`（N = 现有最大 + 1），实时显示「将生成 N 张卡片」与第 1 张正面预览。

## 3. 导入与去重

- apkg：`type == 1` 的模型不再跳过；取第 1 字段 → `stripHtml` → 解析挖空；失败的条目按 `invalid` 逐条报告。
- 去重：填空卡键 = 展开全部答案后的文本走同一 SHA-256 管线（`clozeDedupeKey`），因此 `{{c1::甲}}…{{c2::乙}}` 与 `{{c2::甲}}…{{c1::乙}}` 视为重复。
- 导入报告按**派生卡片数**计数（一条两空填空写 2 张）。CSV 仍只映射正反面。

## 4. 统计口径

- 数据源：`daily_counters`（今日 new/review）、`review_logs`（按 `reviewed_local_date` + `grade` 分档）、`cards`（状态分布、到期）。
- 今日：计数器给「已复习 / 限额」，正确率取今天日志的 `1 − Again/总数`；没有日志时为 `—`。
- 近 30 天：固定 30 条，无复习的日子补 0；堆叠柱状按四档着色。
- 连续天数：从今天回溯；今天还没复习则从昨天起算（避免早上打开显示 0）。
- 未来 7 天到期：用 SQLite `strftime('%Y-%m-%d', due/1000, 'unixepoch', 'localtime')` 按本地日历日分组。
- 状态分布：排除 `deleted_at` 非空与 `suspended = 1`。
- 单科目过滤依赖 `review_logs.card_id → cards.deck_id` 连接；归档孤儿日志（`card_id IS NULL`）只计入「全部科目」。
- 「全部科目」模式限额不可加总，显示 `—`。

## 5. 图表实现

未加依赖：堆叠柱用 `Container` 高度按 30 天最大值归一；正确率趋势用 `CustomPainter` 折线（纵轴 50%–100%，90% 基线，无复习日断线）；到期柱为普通 Container 柱状。

## 6. 数据刷新修复（实机发现）

- 卡库/统计是 shell tab，保活导致「保存卡片后列表与统计停在旧数据」。新增 `dataRevisionProvider`（`Notifier<int>`）：建卡/删卡/导入/恢复/回收站写操作后 `bump()`，卡库与统计 `ref.listen` 后重新取数。

## 7. 验证结果

- `flutter analyze`：**No issues found**。
- `flutter test`：**97 passed**（新增 cloze 解析 8、cloze 派生/复活 5、统计 3、导入填空 3、恢复填空 1；apkg 用例改为接受填空卡）。
- `flutter build apk --debug --target-platform android-x64`：成功；AVD `Pixel8_API36` 安装实跑（截图在 `.shots/`，gitignore）：
  - 统计页空态与有数据态（今日 1/200、新卡 1/20、正确率 100%、连续 1 天、30 天记忆率 100%、到期柱、状态分布 2/1/1/0/0）。
  - 编辑器：切到「填空」、输入带标记文本、「将生成 2 张卡片」、正面预览 `Cloze=[...];decay`。
  - 卡库：两条填空卡分别显示 `Cloze=[...];decay` / `Cloze=core;[...]`，背面均为完整句。
  - 卡片详情：正面「隐藏当前空」、背面高亮 `core`、「类型：填空 · 第 1 空」。
  - 复习页：正面隐藏目标空（`[...]` 高亮），显示答案后 `core` 高亮，四档间隔 1 分钟 / 5.5 分钟 / 10 分钟 / 16 天。

## 8. 实机发现并修复

1. 统计页「未来 7 天到期」卡片 `RenderFlex overflow 4.0 px`（计数/柱/标签总高超出 104）→ 高度改 126。
2. 卡库与统计在 shell tab 保活下去不刷新（见 §6）。

## 9. 仍未验证

- 真实 Anki 导出的 cloze apkg 端到端导入（解析层只有合成 collection 测试）。
- 平板断点（≥600/≥1024）、动态字体缩放、TalkBack、predictive back、手势条安全区。
- 统计在万级 `review_logs` 下的查询耗时；跨时区/DST 边界的「连续天数」与「未来 7 天」。
- 兄弟卡同批出现的体验（未做 bury，V1.1）。

## 10. 追加：/card/:id/history（2026-12-12）

- 第 18 条路由，只读；入口为卡片详情页右上「复习历史」图标。
- 仓储 lib/features/cards/card_history_repository.dart：按 reviewed_at DESC, id DESC 取最近 200 条（第 201 条用于判截断），另查 COUNT 与 SUM(grade = 1) 给总条数与遗忘率；卡片已删返回 null。日志字段 M1a 已齐，**无 schema 变更**。
- 页面 card_history_page.dart：摘要（复习次数 / 遗忘率 / 当前 S / 当前 D / 上次复习）+ 时间线（四档色点、时间、本次间隔、状态迁移、S/D after、用时、elapsed）；空态与已删卡提示。
- 实机修正：时间文案由「今天 12-12 00:21」改为「今天 00:21」（今天/昨天只显示时刻）。
- 验证：analyze 0 issue；flutter test **100 passed**（新增 3：倒序+汇总+遗忘率、201 条截断、空态与已删卡）；AVD 截图 .shots/57-card-history.png。
- 未验证：设备上 200+ 条的真实滚动体验、跨时区/DST 的「今天/昨天/N 天前」、回收站入口。

## 11. 追加：choice 选择题型（2026-12-12）

- 不新增路由、无 schema 变更；一条 note 派生 1 张卡（ord 0），fields_json = {question, options, answer}。
- 编辑器：第三段「选择」；题干 + 2–6 个选项（增删）+ 单选正确答案，默认正确项为第一个；空选项/无题干/越界下标都拒绝保存。
- 仓储：createChoiceNote / updateChoiceNote（更新只改 note，保留 FSRS，不重派生）；_mapCard 填充 choice 字段并给出库摘要文本；existingDedupeKeys 用 choiceDedupeKey。
- 复习：选项直接显示可点；选中后正确项绿✓、错选项红✗、给出对错文案；评分条预选（对→良好/错→重来）加粗，四档仍可改。
- 详情：题干 + 选项列表（正确项 ✓ 加粗），类型显示「选择」。
- 恢复/导入去重键同步支持 question/options，避免空 front/back 互相判重。
- 验证：analyze 0 issue；flutter test **103 passed**（新增 3）；AVD 实跑截图 .shots/58–62（编辑器、未作答、答错、答对、详情）。
- 实机修正：编辑器底部说明按卡型给文案（原先只有正反面/填空两套）。
- 未验证：编辑已有 choice 卡的设备端加载/保存、3–6 个选项与长选项排版、无障碍语义。

## 12. 追加：/tags 标签管理 + 跨科目移动（2026-12-12）

- 第 19 条路由 /tags（卡库右上入口）；跨科目移动在卡片详情「移动到科目」，不新增路由。**无 schema 变更**。
- 标签：当前科目、按使用量排序、显示笔记数/卡片数；重命名成已有名即合并去重；删除只移除标签不删卡；单事务 SQL json_each + json_group_array。
- 移动：按 §5.5 moveNote 单事务更新 notes/cards 的 deck_id（仅未删行），返回卡数；cloze 多卡一起移动。
  守卫：目标缺失/同内容/来源科目活跃会话拒绝；先把租约过期会话置 expired，避免僵尸会话永久阻挡。
- 实机修复 3 项：标签对话框 controller 提前 dispose 崩溃；tags 页 setState 箭头闭包返回 Future；卡库切换科目不刷新（补 currentDeckProvider 监听）。
- 验证：analyze 0 issue；flutter test **114 passed**（新增标签 4、移动 7）；AVD 截图 .shots/63–68。
- 未验证：万级笔记下标签重写耗时、移动与并发评分的时序、平板/字体。

## 13. 追加：/onboarding + bury/leech（schema v2，2026-12-12）

- 第 20 条路由 /onboarding（4 页，可跳过）；首启自动进入由 settings.onboarding_done + go_router redirect 控制，设置→关于可重看。
- **首次真实 schema 迁移**：cards 新增 buried_until / leech，schemaVersion 1→2（onUpgrade addColumn）；备份 schema_version 升 2、恢复兼容 1。
- bury：DeckConfig.auto_bury_siblings（默认开）在评分事务内埋同笔记兄弟卡到本地次日 0 点；取卡条件过滤与过期自动解除；
  手动 bury/unbury 在复习页与详情页，bury 不写日志、不消耗名额。
- leech：DeckConfig.leech_threshold（默认 8，0=关闭）/ leech_action（suspend/mark）；lapses 达阈值标记一次，按动作挂起；详情可清除。
- 设置页：科目「学习参数」新增埋藏开关、阈值与动作单选。
- 验证：analyze 0 issue；flutter test **124 passed**（新增 10）；AVD 截图 .shots/69–79（引导四页、重开不再出现、参数页、埋藏/解除、队列 6→5）。
- 未验证：真实 v1→v2 设备端迁移、设备端 leech 触发、跨时区 bury 边界。

## 14. 追加：/error 故障页与全局错误钩子（2026-12-12）

- 第 21 条路由 /error（top-level，`?title=&message=&detail=&retry=&label=`），并接管 go_router errorBuilder
  兜底未知地址。**无 schema 变更**。
- 诊断信息来自 DiagnosticsStore（内存环 20 条）：只记来源 + 异常类型 + 首行摘要；路径/文件名替换为占位、
  140 字符截断、空白折叠，不落盘、不含卡片正文。复制按钮输出同一套脱敏文本。
- main 装 `FlutterError.onError`（记录后交回原处理，debug 红屏不变）与 `PlatformDispatcher.onError`
  （记录后返回 false），release 下替换 `ErrorWidget.builder` 为友好占位。
- 顺带修既有缺陷：PaperCard 底色挡 ink → ListTile 每次构建报「background color or ink splashes may be invisible」；
  卡片内加透明 Material。设备上一次进设置页原先产生 6 条，修复后 0 条。
- 调试入口：设置 → 关于 →「故障页（调试）」（仅 kDebugMode）。
- 验证：analyze 0 issue；flutter test **141 passed**（新增诊断 12、组件 5）；AVD 截图 .shots/80–85。
- 未验证：release 包占位与真实崩溃采集、未知路由的真机深链（Manifest 无 VIEW filter）、平板/字体/TalkBack。

## 15. 追加：/sync 双向同步（schema v3，2026-12-12）

- 第 22 条路由 /sync（设置入口）。**首次真实引入 notes.uid（schema v3）**：跨设备认同一篇笔记，
  打开库时 backfillNoteUids 补 UUID；备份 schema_version 升 3，恢复兼容 1/2。
- 加密：口令 → PBKDF2-HMAC-SHA256（210000 次）→ AES-256-GCM；明文头只有设备/时间/行数与 KDF 参数。
  口令不保存、不落盘、不进日志与诊断环。
- 介质：SyncProvider 抽象（readAll/writeLocal）；默认为 SAF 选文件（Android 分区存储下唯一不需额外权限
  落盘到网盘目录的路径），文件夹实现留给桌面与测试，WebDAV 留待 V2 接同一接口。
- 合并：科目同名合并保留本机参数；笔记按 uid→去重键认，updated_at 新者胜（删除随 updated_at 传播）；
  卡片 FSRS 取 reps 多/last_review 晚；日志 (card,time,grade) 去重；计数器 max。单事务 + 先归还 active 会话。
- 验证：analyze 0 issue；flutter test **159 passed**（新增加密 5、合并 9、端到端 4）；AVD 截图 .shots/87–97
  （设置入口、同步页、口令门槛、SAF 另存/选取、已保存 15.8 KB、本机包被拒、合并「旧手机 12 篇/12 卡 → 保留本机 12 篇」、
  口令错提示、重装后状态仍在）。
- 设备上同时验证了 v2→v3 迁移：装新包直接启动，数据未丢，notes.uid 自动补齐。
- 未验证：两台真机往返（端到端由双库单测覆盖）、万级库的包体积与耗时、各家网盘 SAF 行为差异。

## 16. 追加：同步介质扩展（文件夹 + WebDAV，2026-12-12）

- 三种介质共用 SyncProvider：SAF 文件（默认）、应用专属文件夹（Android/data/<包名>/files/sync，
  免权限、路径可复制）、WebDAV（PUT/GET/PROPFIND/MKCOL + Basic Auth）。
- WebDAV：目录 dav/paper_space/，缺则 MKCOL；PROPFIND 按 local name 解析（兼容 d:/D: 前缀）；
  401/403 → 认证错误提示；账号与应用密码存本机 app_settings（界面注明明文、不上传、不写日志）。
- 验证：analyze 0 issue；flutter test **165 passed**（新增 fake WebDAV 6 条；真实 WebDAV 用例默认 skip）；
  真实坚果云跑通 MKCOL 201 → PUT 201 → PROPFIND → GET → DELETE 204，凭据仅经环境变量传入。
- 设备端三种介质都跑过（.shots/98–110）：WebDAV 保存配置 → 测试连接「连得上，目录可读写」→ 合并对端
  （旧手机 12 篇/12 卡，保留本机 12 篇）→ 推送 16.4 KB / 39 行；文件夹模式路径为
  /storage/emulated/0/Android/data/io.github.morangsu.paperspace/files/sync，同样完成推送与合并。
- 未验证：万级包在坚果云的上传耗时/配额满表现、Nextcloud 的 PROPFIND 差异、代理与自签证书。