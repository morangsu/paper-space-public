import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/db/database.dart';
import 'core/frame_trace.dart';
import 'core/license_notices.dart';
import 'core/onboarding_gate.dart';
import 'core/providers.dart';
import 'features/ai/embedding_index.dart';
import 'features/ai/vector_selfcheck.dart';
import 'features/error/diagnostics.dart';
import 'features/review/review_repository_impl.dart';
import 'features/settings/seed_service.dart';
import 'features/settings/settings_repository.dart';
import 'app/app.dart';

/// 启动分段计时：用 --dart-define=startup_trace=true 打开。
///
/// 冷启动这 400–500ms 里 Dart 侧到底占多少必须**量**出来，不能凭猜。
const bool _startupTrace = bool.fromEnvironment('startup_trace');
final Stopwatch _bootWatch = Stopwatch()..start();

void _traceBoot(String stage) {
  if (!_startupTrace) return;
  debugPrint('[boot] $stage +${_bootWatch.elapsedMilliseconds}ms');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _traceBoot('binding');
  // 掉帧测量的读数层：只在 --dart-define=frame_trace=true 时挂，
  // 平时是编译期常量 false，一行也不执行。落外部文件，不走 logcat
  // （这台机器的 logcat 会间歇性收不到应用的 flutter 行，见 frame_trace.dart）。
  unawaited(installFrameTrace());

  // 全局错误钩子：脱敏后记入内存环（不落盘），/error 页可查看。
  // 设计文档 §11 要求日志不得含卡片/笔记正文，钩子只记类型与首行摘要。
  installErrorHandlers();
  ensureThirdPartyLicensesRegistered();

  final db = AppDatabase(openPaperDatabase('paper_space'));
  final settingsRepo = DriftSettingsRepository(db);
  _traceBoot('db-constructed');

  // ── 首屏不等设置 ───────────────────────────────────────────────
  // 之前是 `await settingsRepo.load()` 之后才 runApp：那 102ms（真机实测）
  // 屏幕只有原生启动图。现在先 runApp，设置以 Future 注入、读完后自然重建。
  //
  // 顺序上仍要保证「引导门 / 启动页偏好」先于 router 构建就位：
  // PaperSpaceApp 在设置未就绪时只画同色占位帧**不建 router**，
  // 而这两个全局变量就在下面这个 then 里、在 controller 拿到同一个 Future 前赋值。
  final bootstrap = settingsRepo.load().then((s) {
    onboardingRequired = !s.onboardingDone;
    // v2 契约 §7.4：启动页可选（默认总览），由路由在首次落地时改写一次。
    bootStartLocation = s.startLocation;
    _traceBoot('settings-loaded');
    return s;
  });

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        settingsBootstrapProvider.overrideWithValue(bootstrap),
      ],
      child: const PaperSpaceApp(),
    ),
  );
  _traceBoot('runApp-called');

  WidgetsBinding.instance.addPostFrameCallback((_) {
    _traceBoot('first-frame');
  });

  // 首帧之后：示例数据（仅 debug）与 uid 回填，都不挡首屏。
  runPostFirstFrameTasks(db, settingsRepo: settingsRepo, settings: bootstrap);
}

/// 首帧之后再做的维护工作（不阻塞首屏）。
///
/// 以前这些排在 runApp 之前，等于让用户盯着启动图等：
/// - backfillNoteUids：可能扫全表的 SELECT + 逐行 UPDATE
///
/// 全部幂等，失败也只记诊断、不弹窗——它们不影响用户当下要做的事。
void runPostFirstFrameTasks(
  AppDatabase db, {
  required DriftSettingsRepository settingsRepo,
  required Future<AppSettings> settings,
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(() async {
      try {
        await backfillNoteUids(db);
      } catch (e) {
        // 脱敏后进内存诊断环（不落盘、不含笔记正文），/error 页可查。
        diagnostics.record(e, source: 'backfillNoteUids');
      }

      // 清掉上次运行时留下的活跃会话。
      //
      // review_sessions 里 status=0 的行代表「这一轮还没结束」，它们占着
      // daily_counters 的 reserved_review / reserved_new。正常结束会归还，
      // 但进程被杀、崩溃、或页面被保活后一直续租，预留就永远挂在那里
      // （真机实测：deck 1 的 reserved_review 卡在 5，用户早就没在复习了）。
      //
      // 放在首帧之后：这是纯粹的维护动作，不该出现在启动路径上。
      // 幂等 —— closeAllActiveSessions 只动 status=0 的行，并逐个归还预留。
      try {
        final closed = await DriftReviewRepository(db)
            .closeAllActiveSessions(now: DateTime.now().toUtc());
        if (closed > 0) {
          debugPrint('[boot] 清理了 $closed 个残留复习会话');
        }
      } catch (e) {
        diagnostics.record(e, source: 'closeAllActiveSessions');
      }

      // 修掉历史遗留的坏种子卡（幂等）。放在 seed 之前：
      // 它要处理的是「已经播种过的库」，跟这次要不要播种无关。
      try {
        final repaired = await SeedService(db).repairLegacySeeds();
        // 无条件打一行：0 也要能看见，否则分不清「没跑」和「跑了没匹配上」。
        debugPrint('[boot] repairLegacySeeds -> $repaired');
      } catch (e) {
        diagnostics.record(e, source: 'repairLegacySeeds');
      }

      // 只在 debug 构建写示例数据；正式包保持空库（Q14 决定）。
      if (!kDebugMode) return;
      try {
        final s = await settings;
        if (s.seededVersion >= SeedService.currentVersion) return;
        final seeded = await SeedService(db)
            .ensureSeeded(seededVersion: s.seededVersion);
        if (seeded) {
          await settingsRepo.save(
            s.copyWith(seededVersion: SeedService.currentVersion),
          );
        }
      } catch (e) {
        diagnostics.record(e, source: 'seed');
      }
    }());
  });

  // 向量索引补齐放在首帧之后单独一轮：它在有卡要补时会加载 23MB 模型、
  // 跑几百次推理（真机约 16ms/张），绝不能进启动路径。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(() async {
      // release/AOT 自检：只在 --dart-define=vector_selfcheck=true 时跑，
      // 结果落外部存储，供 adb pull 检查（release 包不能用 run-as）。
      try {
        await runVectorSelfCheck();
      } catch (e) {
        diagnostics.record(e, source: 'vectorSelfCheck');
      }
      try {
        final indexer = EmbeddingIndexer(db);
        // 一次启动把待补齐的全部补完（旧实现单轮上限 2000，5000 张要分 3 次启动）。
        // 走 requestBackfill 以便与 EmbeddingBootstrap 的补齐合并成一轮。
        await indexer.requestBackfill();
      } catch (e) {
        // 向量索引是锦上添花：失败只记诊断，不影响复习与提问。
        diagnostics.record(e, source: 'embeddingIndex');
      }
    }());
  });
}
