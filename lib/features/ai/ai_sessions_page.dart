import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';

/// /ai/sessions —— 全部会话列表。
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
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          itemCount: sessions.length,
                          itemBuilder: (context, i) {
                            final s = sessions[i];
                            return Dismissible(
                              key: ValueKey(s.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                color: t.colors.danger.withValues(alpha: 0.12),
                                child: Icon(Icons.delete_outline, color: t.colors.danger),
                              ),
                              onDismissed: (_) async {
                                await ref.read(aiRepositoryProvider).deleteSession(s.id);
                                _reload();
                              },
                              child: PaperCard(
                                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                onTap: () => context.push('/ai/session/${s.id}'),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            s.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            s.kind.label,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: t.colors.hint,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: t.colors.text3,
                                    ),
                                  ],
                                ),
                              ),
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
