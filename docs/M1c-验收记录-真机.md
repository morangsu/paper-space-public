# M1c 真机验收记录（2026-12-12）

## 0 设备与环境

| 项 | 值 |
|---|---|
| 机型 | vivo V2445EA（PD2445，MT6878 天玑 7300） |
| 系统 | Android 16（API 36） |
| ABI | arm64-v8a |
| 屏幕 | 1080×2408，density 480（DPR 3.0），状态栏挖孔 97px |
| Root | KSU 临时 root；无 /system/bin/su（su_compat=0），走 /data/local/tmp/ksudxy debug su |
| 包 | debug arm64（视觉巡检）、profile arm64（性能基线） |

## 1 性能基线（profile 模式，flutter drive --profile）

| 场景 | 样本 | P50 | P95 | Max |
|---|---|---|---|---|
| quota（日配额查询） | 30 | 0.60–1.29 ms | **2.05 ms** | 3.92 ms |
| startSession（取卡 + 预留 + 建会话） | 20 | 4.92 ms | **13.53 ms** | 16.66 ms |
| submitReview（评分事务：卡片 + 日志 + 计数器 + bury） | 400 | 8.63 ms | **14.79 ms** | 22.18 ms |
| engine.review（纯 FSRS，不进库） | 200 | <0.01 ms | **<0.01 ms** | 0.05 ms |

结论：评分事务 P95 14.79 ms，低于 60 Hz 一帧 16.6 ms；瓶颈在 Drift 事务与后台 isolate 往返，不在 FSRS 计算。

复现命令（integration_test/perf_test.dart）：

    flutter drive --driver=test_driver/integration_test.dart \
      --target=integration_test/perf_test.dart -d 设备ID --profile

结果同时写到 Android/data/io.github.morangsu.paperspace/files/bench.txt。

## 2 真机发现并修复（4 项）

1. **系统字号被覆盖**：App 用 MediaQuery.copyWith(textScaler: 应用内字号) 覆盖系统倍率，Android 无障碍放大字体对 App 无效（.shots/116-real-font13.png 与默认一模一样）。改为「系统倍率 × App 缩放」钳制 0.85–2.0（app.dart combineTextScale + text_scale_test），修复后 1.3 倍明显放大（.shots/117-font13-fixed.png）。
2. **四档评分按钮溢出**：SizedBox(height: 56) 固定高，1.3 倍字号下 GradeButton 溢出 5–17px。改为 ConstrainedBox(minHeight: 56) + 内边距，按钮随文字长高。
3. **统计图例横向溢出**：近 30 天图例 Row 在 1.3 倍下右溢出 19px，改 Wrap。
4. **同步介质选择器**：SegmentedButton 三段文字在 1.3 倍下换行并把卡片撑坏，改 Wrap + ChoiceChip。

修复后复跑巡检：**14 张截图、0 条 RenderFlex overflow、2 个用例全绿**。

## 3 巡检截图（.shots/device/）

浅色主流程：01 复习正面、02 显示答案（四档 + 预计间隔）、03 评分后下一张、04 卡库、05 统计、06 标签、07 同步、08 故障页、09 关于。

深色 + 1.3 倍字号：10 复习正面、11 显示答案、12 卡库、13 统计、14 同步。

巡检方法：integration_test/ui_tour_test.dart + test_driver/ui_tour_driver.dart（App 内 WidgetTester 驱动、binding.takeScreenshot，图片由 driver 写到宿主 .shots/device）。

## 4 为什么不用 adb 点

这台 vivo 上 adb shell input tap 对第三方 App 完全无效（系统「设置」可正常被点，Flutter 窗口收不到），root 通道（ksudxy debug su）也一样；所以页面驱动与截图走 App 内集成测试，不依赖注入。

## 5 本轮仍未覆盖

- 横屏（2560×1600）、分屏/自由窗口下的布局。
- TalkBack 语义、predictive back、手势条安全区。
- 真实 .apkg 端到端导入、导出后分享面板落盘（都依赖系统文件选择器点击）。
- 深浅色对比度量化：深色统计卡里「0/20」在 1.3 倍下会折行（不溢出，但观感差），待收拾。
- 万级 review_logs 的统计耗时。

## 6 平板断点验收（wm size / wm density 覆盖）

物理屏不变（1080×2408 @480dpi），只用 wm 覆盖逻辑尺寸，跑同一套巡检：

| 断点 | 命令 | 逻辑尺寸 | 命中布局 |
|---|---|---|---|
| 手机（对照） | wm size reset; wm density reset | 360×802 dp | 底部 NavigationBar |
| 中屏 | wm size 1600x2560; wm density 320 | 800×1280 dp | NavigationRail 72dp + 四项标签 |
| 大屏 | wm size 1600x2560; wm density 240 | 1067×1706 dp | 侧栏 220dp + 内容区 |

截图经 SHOT_DIR 写到 `.shots/tablet-rail/` 与 `.shots/tablet-sidebar/`，不覆盖手机基线 `.shots/device/`（driver 新增 SHOT_DIR 环境变量，默认仍是 device）。

结果：两轮均 `All tests passed`、exit 0、0 条 RenderFlex overflow，各 14 张；浅色与深色 + 1.3 倍字号在两种断点下都不溢出，1067dp 下四档评分按钮均分四列。

暴露的两个设计缺口（**未修**，需要先定方案）：

1. **内容宽度无上限（已修，见设计文档附录 L）**：1067dp 下卡片与正文横向铺满（1600px 宽，约 60+ 汉字/行）。已加 `kContentMaxWidth = 840` + `ContentWidth` / `contentPadding`：正文与表单居中、卡库保持通栏；修复后两档断点复跑（每档 24 张）、0 条 overflow。
2. **壳外路由不带壳（已修，见设计文档附录 M）**：这些页面在 StatefulShellRoute 之外，≥600dp 时既无 rail 也无侧栏。已抽出 `ShelledPage`：≥600dp 套上与主壳同款的 rail/侧栏（无选中项），<600dp 原样返回；覆盖 /decks、/deck/:id、/card/:id、/import、/trash、/stats、/tags、/sync、/error、/settings/*。

复现：

    adb shell wm size 1600x2560 && adb shell wm density 320
    SHOT_DIR=E:/HarnessWorkspace/harness/paper_space/.shots/tablet-rail \
      flutter drive --driver=test_driver/ui_tour_driver.dart \
      --target=integration_test/ui_tour_test.dart -d <设备ID> --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
    adb shell wm size reset && adb shell wm density reset

验收结束后已复位到物理 1080×2408 / 480dpi，系统字号 1.0。

## 7 release 包验收（v1.0.0，2026-12-12）

| 项 | 结果 |
|---|---|
| 安装 | 先 `adb uninstall`（签名从 debug 换成 release，必须卸载）再 `adb install app-release.apk`，Success |
| 确认是 release | `dumpsys package` 的 `pkgFlags` = `[HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP]`，不再含 DEBUGGABLE |
| 冷启动 | `am start -W` TotalTime **1311 ms**，Status ok，引导页正常渲染（.shots/release-smoke/10-vivo-launch.png） |
| 真实 .apkg 导入 | 用 tool/make_sample_apkg.py 生成的真实 Anki schema 11 包（collection.anki2 + col.models JSON，含正反面 + cloze），推到 /sdcard/Download 后由界面导入：**2 条笔记 / 3 张卡**（cloze 的 2 个空各派生 1 张） |
| 导出落盘 | 设置 → 数据与隐私 → 导出备份，经系统分享保存到 `下载/分享保存/paper_space-2026-12-12T062100.json`（3594 B）；头部 `format=paper_space.backup`、`format_version=2`、`schema_version=3`，notes/cards/decks 数量与库内一致 |
| logcat | 无应用侧 FATAL/AndroidRuntime/Exception；只有 SurfaceView 缓冲告警与 Play 商店噪声 |

导入后的备份内容（节选，证明 apkg 字段与 cloze 都被正确解析）：

    note 1 model=basic  fields={"front":"问：水的化学式是什么？","back":"答：H₂O"}
    note 2 model=cloze  fields={"text":"{{c1::东京}}是日本的首都，最高峰是{{c2::富士山}}。"}
    card 1 note=1 ord=0 · card 2 note=2 ord=1 · card 3 note=2 ord=2


**7.1 恢复（合并）在 release 上**

用户实际执行「设置 → 数据与隐私 → 从备份恢复」并截图：
预览报告 `格式 v2 · schema 3 · 来自 1.0.0+1`，科目 新建 0 / 合并 1，笔记 写入 0 / 跳过重复 2，
卡片 0，计数器 合并 1；并提示「同名科目『测试』已合并到现有科目（保留本地参数）」。
完成报告：笔记 跳过重复 2、卡片 写入 0 / 跳过 3、计数器 合并写入 1、设置 补入 0 项。
即同一份备份恢复回同一个库是**幂等**的，不产生重复行。

**7.2 复习闭环与持久化（release）**

用户评了 3 张里的 2 张；杀进程后 14:29 冷启动（`FATAL EXCEPTION` 计数 0），科目仍停在「测试」，
数据未丢。队列此时为 0/0 —— **预期行为**：填空卡的两个空属于同一条笔记，
「评分后自动埋藏兄弟卡」（`DeckConfig.autoBurySiblings` 默认 true）把同笔记的另一个空埋到次日 0 点，
取卡语句 `AND (buried_until IS NULL OR buried_until <= ?)` 会跳过它（review_repository_impl.dart:40/56/243）。
要当天复习可在「科目 → 学习参数」关掉该开关。人工复查卡库：未评的那张确实带「埋藏」标记（明天）。

**本节仍未做**：同步 pull/push 在 release 上、TalkBack / predictive back / 手势条安全区、万级 review_logs 压测。


