import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';
import 'ai_session_list.dart';

/// /ai/sessions —— 全部会话列表。
///
/// 条目与常驻列、抽屉**共用** [AiSessionListTile]，别再各写一套。
class AiSessionsPage extends ConsumerStatefulWidget {
  const AiSessionsPage({super.key});

  @override
  ConsumerState<AiSessionsPage> createState() => _AiSessionsPageState();
}

class _AiSessionsPageState extends ConsumerState<AiSessionsPage> {
  Future<List<AiSession>>? _future;

  void _reload() {
    setState(() {
      _future = ref.read(aiRepositoryProvider).listSessions(limit: 100);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              children: [
                PageHeader(
                  title: '全部会话',
                  subtitle: '按最近使用排序',
                  actions: [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder<List<AiSession>>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final sessions = snapshot.data!;
                      if (sessions.isEmpty) {
                        return const EmptyState(
                          icon: Icons.chat_bubble_outline,
                          title: '还没有会话',
                          hint: '回 AI 首页，点任意一个能力开始。',
                        );
                      }
                      return ContentWidth(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          itemCount: sessions.length,
                          separatorBuilder: (context, i) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final s = sessions[i];
                            return AiSessionListTile(
                              session: s,
                              onTap: () => openAiSession(context, s),
                              onDelete: () async {
                                await ref
                                    .read(aiRepositoryProvider)
                                    .deleteSession(s.id);
                                _reload();
                              },
                            );
                          },
                        ),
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
