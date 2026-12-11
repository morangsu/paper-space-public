# M1b 实机验收记录（Pixel8_API36 / Android）

> 2026-12-11 夜，用户选择「起 AVD 实跑并截图验收（含恢复/回收站路径）」。
> 环境：Flutter 3.50.3 / Dart 3.14.3；AVD `Pixel8_API36`（x86_64，1080x1920，dpr 2.625，Android 36）；
> APK：`build/app/outputs/flutter-apk/app-debug.apk`（debug，target-platform android-x64）。

## 1. 验证方式

- `emulator -avd Pixel8_API36 -no-window -gpu swiftshader_indirect` 启动；
- `flutter build apk --debug --target-platform android-x64` → `adb install -r` → `am start`；
- 通过 `adb shell input tap` 驱动、`adb exec-out screencap` 截图（截图在 `.shots/`，已 gitignore）。

## 2. 已实跑通过的路径

| # | 路径 | 截图 | 结果 |
|---|---|---|---|
| 1 | 冷启动 → 复习页空态（修前） | 01 | 通过，但发现「首次进入未自动取卡」 |
| 2 | 卡库列表 + 统计 + 悬浮导航 | 02 | 通过，FAB 与导航重叠（已修） |
| 3 | 复习取卡 0/6、卡面/丝带/状态 chip | 03 | 通过 |
| 4 | 显示答案：题目位置不动、答案展开、四档（1 分钟 / 5.5 分钟 / 10 分钟 / 16 天） | 04 | 通过，数值与 §6.2.3 一致 |
| 5 | 连续评分与进度 2/6 | 06 | 通过 |
| 6 | 队列清空 → 空态 | 07 | 通过 |
| 7 | 停止复习确认框 → 会话页（今日已复习 6 / 新卡 6 / 剩余 194） | 14, 15 | 通过 |
| 8 | 新建卡片 → 保存 toast | 08, 10 | 通过；保存后未离页（已修） |
| 9 | 设置首页 + 今日进度 | 16 | 通过（quota 卡片被悬浮导航压住，已加大底部留白） |
| 10 | 科目管理（3 个科目、当前标记） | 17, 38 | 通过 |
| 11 | 科目详情 + 学习参数（记忆率、限额、步骤） | 18, 19 | 通过 |
| 12 | 数据与隐私（导出/恢复/回收站） | 20 | 通过 |
| 13 | 卡片详情（正反面、S/D、可提取性、下一间隔） | 21b | 通过 |
| 14 | 删除确认 → 软删除 | 23 | 通过 |
| 15 | 回收站列表（科目名/日期/复选）→ 批量条 | 24, 25 | 通过 |
| 16 | 恢复所选 → toast「已恢复 1 项」+ 回收站空 + 卡库回到 7 张 | 26, 27 | 通过 |
| 17 | 外观 → 深色主题全局生效（含导航、卡片、按钮） | 28~30 | 通过 |
| 18 | 导入页（dark） | 32 | 通过 |
| 19 | 恢复：SAF 选文件 → 预览（v2 / 计数 / 行数不符警告）→ 恢复完成报告 | 33~37 | 通过（含 manifest 行数校验命中） |
| 20 | 恢复后科目管理出现「恢复测试科目」并设为当前 | 38 | 通过 |

启动图标（珊瑚橙 + heroicons 书页，自适应 vector）在桌面已生效（见 14-session 背景截图）。

## 3. 实机发现并已修复的问题

1. **首次进入不取卡**：`initState` 里希望在首帧后取卡，但那时 `decksProvider` 仍是 loading，`currentDeck` 为 null 直接退化为空态。改为监听 `decksProvider` 就绪后触发一次取卡（科目为空时也触发，把 loading 收成空态）。
2. **队列用完后加卡无法继续**：空态只有「去卡库看看」。按 §12「用完可再开一批」补了「再开一批」按钮，直接重取。
3. **编辑器保存后停在空表单**：`/editor` 是 shell 的 tab，没有可 pop 的栈。改为 `canPop ? pop : go('/library')`。
4. **FAB 压住悬浮导航**：卡库 FAB 增加 84dp 底部留白。
5. **设置页末尾卡片被导航遮挡**：列表底部留白 96 → 150。
6. （环境，非代码）构建链三处修复，见下节。

## 4. 构建环境改动（都是本机环境，不是项目逻辑）

1. **Gradle 全局 init 脚本**：`<本机路径已脱敏>` 原只给 settings 层注入镜像，插件自带的 `buildscript`（`android_file_picker`、`share_plus`）仍走 `dl.google.com` 并挂起。已扩展为：`gradle.beforeSettings` / `settingsEvaluated` 注入 pluginManagement、dependencyResolutionManagement、**settings.buildscript**；`gradle.beforeProject` 只注入 `project.buildscript`（不动依赖仓库，避免 `FAIL_ON_PROJECT_REPOS`）；并把不可达官方源从仓库集合**移除**（原来只移到末尾，会挂起）。备份：`init.gradle.bak_m1b_20261211`。
2. **Flutter 引擎制品源**：`storage.googleapis.com` 在本机不可达。构建需 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`（已实测该镜像返回 206）。
3. **Kotlin 增量编译**：本机关闭（`kotlin.incremental=false`），否则 `Could not close incremental caches` 必失败；同时给 Gradle HTTP 设了连接/读取超时（`systemProp.org.gradle.internal.http.*`）。

## 5. 未覆盖 / 遗留

1. 导入（apkg/CSV）只验证了页面与解析单测，**未在设备上真实选包导入**。
2. 导出走了 UI 按钮，但未校验分享面板落盘结果（代码路径已单测覆盖 JSON 结构）。
3. 平板（宽 ≥600/≥1024 的 rail/侧栏）未验证：AVD 为手机尺寸。
4. 动态字体缩放、TalkBack、predictive back、手势条 safe-area 未验证。
5. 深色模式下系统状态栏图标对比度由系统控制，未做专门适配。
6. 真机性能基线（评分事务 P95）仍未测。
