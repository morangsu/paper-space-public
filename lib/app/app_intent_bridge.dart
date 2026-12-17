import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_intents.dart';
import '../core/onboarding_gate.dart';
import '../core/providers.dart';
import '../features/practice/practice_import.dart';
import 'app_router.dart';

/// 监听系统分享/文件打开/桌面快捷方式，把题库 JSON 送到刷题导入预览。
///
/// 挂在 MaterialApp.router 的 builder 里：此时 ProviderScope 与 router 都已就绪，
/// 冷启动的初始意图（getInitialIntent）在首帧后再派发，避免打断首屏构建。
class AppIntentBridge extends ConsumerStatefulWidget {
  const AppIntentBridge({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppIntentBridge> createState() => _AppIntentBridgeState();
}

class _AppIntentBridgeState extends ConsumerState<AppIntentBridge> {
  bool _initialRequested = false;

  @override
  void initState() {
    super.initState();
    AppIntents.setHandler(_handleRemote);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  Future<void> _loadInitial() async {
    if (_initialRequested) return;
    _initialRequested = true;
    final payload = await AppIntents.readInitial();
    if (payload != null && mounted) await _dispatch(payload);
  }

  Future<void> _handleRemote(AppIntentPayload payload) async {
    if (!mounted) return;
    await _dispatch(payload);
  }

  Future<void> _dispatch(AppIntentPayload payload) async {
    if (payload.kind == 'share_error') {
      _showMessage(payload.message ?? '无法读取分享内容');
      return;
    }
    // 首启引导未完成时路由门禁会改写目标，不在这里抢导航；用户完成引导后再分享即可。
    if (onboardingRequired) return;
    switch (payload.kind) {
      case 'shortcut':
        if (payload.target == 'practice_resume') {
          await _openResume();
        } else {
          _pushIfNeeded('/practice');
        }
      case 'share_file':
        final path = payload.path;
        if (path == null || path.isEmpty) {
          _showMessage('分享的文件路径为空');
          return;
        }
        _pushImport(
          PracticeImportSource.file(
            path,
            displayName: payload.name,
            temporary: true,
          ),
        );
      case 'share_text':
        final text = payload.text;
        if (text == null || text.trim().isEmpty) {
          _showMessage('分享内容里没有题库 JSON');
          return;
        }
        _pushImport(
          PracticeImportSource.text(text, displayName: payload.name),
        );
      default:
        break;
    }
  }

  Future<void> _openResume() async {
    try {
      final data = await ref.read(practiceRepositoryProvider).load();
      if (!mounted) return;
      final session = data.activeSession;
      if (session != null && data.bankById(session.bankId) != null) {
        appRouter.push('/practice/session/${session.bankId}?resume=1');
        return;
      }
    } catch (_) {
      // 读不到题库时退化为打开刷题首页。
    }
    if (mounted) _pushIfNeeded('/practice');
  }

  void _pushIfNeeded(String location) {
    try {
      final current = appRouter.routerDelegate.currentConfiguration.uri.path;
      if (current == location) return;
    } catch (_) {
      // 路由尚未挂载时忽略去重，直接 push。
    }
    appRouter.push(location);
  }

  void _pushImport(PracticeImportSource source) {
    appRouter.push('/practice', extra: source);
  }

  void _showMessage(String message) {
    rootScaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
