import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'diagnostics.dart';

/// /error：故障态页（设计文档附录 H）。
///
/// 两种来源：
/// - 显式跳转：`/error?title=&message=&detail=&retry=&label=`；
/// - go_router 找不到路由时由 `errorBuilder` 兜底（见 app_router.dart）。
///
/// 页面只展示脱敏后的信息，不复制任何卡片/笔记正文。
class ErrorPage extends StatelessWidget {
  const ErrorPage({
    super.key,
    this.title,
    this.message,
    this.detail,
    this.retryPath,
    this.retryLabel,
    this.store,
  });

  final String? title;
  final String? message;
  final String? detail;

  /// 非空时「重试」= 跳到该路由；为空时退回上一页（无上一页则回复习）。
  final String? retryPath;
  final String? retryLabel;

  /// 测试注入；默认用全局内存环。
  final DiagnosticsStore? store;

  DiagnosticsStore get _store => store ?? diagnostics;

  /// 重试：有 retryPath 就跳过去；否则退回上一页，再无上一页就回复习。
  /// 用 `maybeOf` 而非 `context.go`，页面在没有 GoRouter 的场景（单元测试、
  /// 被嵌进普通 Navigator）也不会抛「No GoRouter found in context」。
  void _retry(BuildContext context) {
    final target = retryPath;
    if (target != null && target.isNotEmpty) {
      GoRouter.maybeOf(context)?.go(target);
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    GoRouter.maybeOf(context)?.go('/review');
  }

  Future<void> _copyReport(BuildContext context) async {
    final report = buildDiagnosticReport(
      store: _store,
      message: message,
      detail: detail,
    );
    await Clipboard.setData(ClipboardData(text: report));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(AppStrings.errorCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final text = (message ?? '').trim();
    final extra = (detail ?? '').trim();
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: title ?? AppStrings.errorTitle,
                  subtitle: AppStrings.errorSubtitle,
                  showBack: true,
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: _store,
                    builder: (context, _) {
                      final records = _store.records;
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                        children: [
                          _FaultCard(
                            message: text.isEmpty
                                ? AppStrings.errorNoDetail
                                : text,
                            detail: extra.isEmpty ? null : extra,
                            retryLabel:
                                retryLabel ??
                                (retryPath == null
                                    ? AppStrings.retry
                                    : AppStrings.errorBackReview),
                            onRetry: () => _retry(context),
                            onBack: Navigator.of(context).canPop()
                                ? () => Navigator.of(context).pop()
                                : null,
                          ),
                          const SizedBox(height: 16),
                          _DiagnosticsCard(
                            count: records.length,
                            onCopy: () => _copyReport(context),
                          ),
                          if (records.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _RecentCard(store: _store, records: records),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FaultCard extends StatelessWidget {
  const _FaultCard({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    this.detail,
    this.onBack,
  });

  final String message;
  final String? detail;
  final String retryLabel;
  final VoidCallback onRetry;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.colors.danger.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(t.radii.lg),
        border: Border.all(color: t.colors.danger.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: t.colors.danger, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: t.colors.danger,
                  ),
                ),
              ),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail!,
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: t.colors.text2,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(retryLabel),
              ),
              if (onBack != null)
                OutlinedButton.icon(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text(AppStrings.errorBackPrev),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DiagnosticsCard extends StatelessWidget {
  const _DiagnosticsCard({required this.count, required this.onCopy});

  final int count;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.science_outlined, size: 18, color: t.colors.text2),
              const SizedBox(width: 8),
              const Text(
                '诊断信息',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '$count 条',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            AppStrings.errorDiagnosticsHint,
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onCopy,
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            label: const Text(AppStrings.errorCopy),
          ),
        ],
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.store, required this.records});

  final DiagnosticsStore store;
  final List<DiagnosticRecord> records;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history, size: 18, color: t.colors.text2),
              const SizedBox(width: 8),
              const Text(
                AppStrings.errorRecent,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              TextButton(
                onPressed: store.clear,
                child: const Text(AppStrings.errorClear),
              ),
            ],
          ),
          const Divider(height: 16),
          for (final record in records)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      formatStamp(record.at),
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      record.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: t.colors.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
