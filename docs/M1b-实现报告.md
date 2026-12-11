# M1b 实现报告（纸间 · PaperSpace）

> 范围（用户指定 ③）：恢复（§10 全流程）、卡库标签过滤、/trash 回收站。
> 明确不做：cloze/choice 卡型、/stats、/card/:id/history、跨 deck 移动 note、真机性能基准、CSV 备份、媒体导入。

## 1. 恢复（§10）

入口：设置 →「数据与隐私」→「从备份恢复（JSON）」；选文件 → 预览对话框 → 确认 → 单事务写入 → 报告。

| 环节 | 实现 |
|---|---|
| 备份格式 | 导出升级为 v2：format=paper_space.backup、format_version=2、schema_version=1、app_version、exported_at、manifest.tables（行数） |
| 旧格式兼容 | v1（paper_space.backup.v1，无 manifest）按 schema 1 读取，预览给「旧格式，跳过行数校验」警告 |
| 版本门禁 | format_version > 2 或 schema_version > 1 → 拒绝并提示升级 |
| ID 映射 | deckMap / noteMap / cardMap 全链路改写 FK（顺序：decks → notes → cards → logs → counters） |
| 科目同名 | 与本地未删科目同名则合并（保留本地参数；本地为 {} 且备份有配置时补入），并入预览警告 |
| 去重 | §6.3 规范化哈希；与本地同科目已有内容、同包内重复都跳过并计数 |
| 软删行 | 备份里 deleted_at 非空的 deck/note/card 跳过（不重建回收站内容），其日志按映射缺失归档 |
| 复习日志 | card_id 为 NULL 原样保留；命中映射改写；缺失映射置 NULL 并计入「孤儿归档」 |
| 计数器 §10.2 | 同日/历史/未来一律保留（审计行），同日与本地逐列取 max；reserved_* 一律归零；只影响当天限额 |
| 前置条件 §10.1 | 恢复前 closeAllActiveSessions（不区分是否超时）归还全部预留；恢复期间 restoreGateProvider 禁止开始复习 |
| 事务边界 | 映射 + 写入 + 计数器合并在同一事务；失败整体回滚 |
| 设置 | 只补缺失键；theme_mode / font_scale / reduced_motion / seeded_version 不覆盖；current_deck_id 按 deckMap 改写且仅当本地缺失 |

## 2. 标签过滤

- CardRepository.listCards(tags: [...]) 走 SQLite JSON1：json_each(tags_json) 命中数 = 选中标签数（与语义）。
- availableTags(deckId) 聚合当前科目全部标签并排序。
- 卡库页新增标签 chip 行（多选 + 清除筛选），与文本搜索叠加；筛选无结果时给专门空态。
- 未新增 /tags 管理页（按 Q3 决定仍延后）。

## 3. 回收站（§5.6）

- 新增第 16 条路由 /trash；入口在卡库页右上与设置「数据与隐私」。
- 列表：软删除的科目（含其下笔记数）与笔记/卡片；科目已删时其下笔记不单独列出（避免重复项）。
- 恢复：复活原行（清 deleted_at），不插新行；若 (note_id, ord) 已有活跃卡触发部分唯一索引，事务回滚并把笔记恢复回删除态、报错提示。
- 彻底删除：二次确认 +「同时清除复习日志」勾选（默认不勾）。默认路径先把 review_logs.card_id 置 NULL 再物理删卡；勾选则先删日志。科目物理删额外清理其 review_sessions、daily_counters（FK 约束）。
- 批量：勾选多项后「恢复所选 / 彻底删除」。

## 4. 验证结果（本机实跑）

| 项 | 结果 |
|---|---|
| flutter analyze | No issues found |
| flutter test | 77 passed（M1a 58 + 恢复 7 + 标签 6 + 回收站 6） |

新增用例：

- restore_service_test.dart（7）：dry-run 不写库、同名合并 + ID 重映射 + 日志孤儿、计数器 max/历史/未来 + 预留归零、active 会话前置归还、v1 兼容、版本门禁、设置不覆盖。
- tag_filter_test.dart（6）：标签聚合、单标签、多标签「与」、不存在标签、搜索叠加、空标签不过滤。
- trash_repository_test.dart（6）：软删→回收站→恢复、恢复科目、彻底删除保留日志（NULL）、勾选清日志、删科目连带清理、唯一索引冲突回滚。

## 5. 未验证 / 风险

1. 未在 AVD/真机实跑：恢复的文件选择（SAF）、回收站批量操作的手势与性能未验证。
2. 未测 flutter build apk。
3. 大备份包（万级行）的单事务恢复耗时未测；当前为单事务，超过内存承受量时需改分批（§10 允许分批 + 报告）。
4. 恢复的 JSON 未设体积上限，超大文件只靠 UI 关闭按钮中断（未做流式读取）。

## 6. 下一步建议

- 真机基准（§7 两项 P95）+ 视觉验收。
- /stats、/card/:id/history、cloze/choice。
- 备份 CSV 变体与恢复分批（万级数据集）。
