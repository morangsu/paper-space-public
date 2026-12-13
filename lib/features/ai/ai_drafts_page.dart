import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/dedupe.dart';
import 'ai_repository.dart';

/// /ai/drafts —— 草稿审阅（契约 §3.7）。
///
/// 列表可勾选 → 「入库所选（n）」/「全部丢弃」；入库走现有去重（dedupe）。
class AiDraftsPage extends ConsumerStatefulWidget {
  const AiDraftsPage({super.key});

  @override
  ConsumerState<AiDraftsPage> createState() => _AiDraftsPageState();
}

class _AiDraftsPageState extends ConsumerState<AiDraftsPage> {
  Future<List<AiDraft>>? _future;
  final Set<int> _selected = {};
  bool _busy = false;

  void _reload() {
    setState(() {
      _future = ref.read(aiRepositoryProvider).listDrafts();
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
                  title: '草稿审阅',
                  subtitle: '入库前由你确认；重复的会跳过',
                  actions: [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder<List<AiDraft>>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final drafts = snapshot.data!;
                      if (drafts.isEmpty) {
                        return const EmptyState(
                          icon: Icons.inbox_outlined,
                          title: '没有待审草稿',
                          hint: '在 AI 会话里点「存为卡」，草稿会出现在这里。',
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        itemCount: drafts.length,
                        itemBuilder: (context, i) => _draftTile(t, drafts[i]),
                      );
                    },
                  ),
                ),
                _actionBar(t),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _draftTile(PaperTheme t, AiDraft draft) {
    final selected = _selected.contains(draft.id);
    return PaperCard(
      padding: const EdgeInsets.all(14),
      color: selected ? t.colors.accentSoft : null,
      onTap: () => setState(() {
        if (!_selected.remove(draft.id)) _selected.add(draft.id);
      }),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 18,
                color: selected ? t.colors.accentStrong : t.colors.text3,
              ),
              const SizedBox(width: 8),
              if (draft.tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    draft.tags.take(2).join(' · '),
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
                ),
              const Spacer(),
              Text(
                'AI 草稿',
                style: TextStyle(fontSize: 10, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            draft.front,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            draft.back,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text3),
          ),
        ],
      ),
    );
  }

  Widget _actionBar(PaperTheme t) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : _discardAll,
              child: const Text('全部丢弃'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: (_busy || _selected.isEmpty) ? null : () => _import(_selected.toList()),
              child: Text('入库所选（${_selected.length}）'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _discardAll() async {
    setState(() => _busy = true);
    final repo = ref.read(aiRepositoryProvider);
    final drafts = await repo.listDrafts();
    for (final d in drafts) {
      await repo.deleteDraft(d.id);
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _busy = false;
    });
    _reload();
  }

  Future<void> _import(List<int> ids) async {
    setState(() => _busy = true);
    final repo = ref.read(aiRepositoryProvider);
    final cardRepo = ref.read(cardRepositoryProvider);
    final deckId = ref.read(currentDeckProvider)?.id;
    if (deckId == null) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先选一个科目')),
      );
      return;
    }
    // 去重键与现有导入一致：用正反面拼出的全文做键。
    final existing = await cardRepo.existingDedupeKeys(deckId);
    var imported = 0;
    var skipped = 0;
    for (final id in ids) {
      final drafts = await repo.listDrafts();
      final draft = drafts.where((d) => d.id == id).firstOrNull;
      if (draft == null) continue;
      final key = dedupeKey(front: draft.front, back: draft.back);
      if (existing.contains(key)) {
        skipped++;
      } else {
        final cardId = await cardRepo.createBasicCard(
          deckId: deckId,
          front: draft.front,
          back: draft.back,
          tags: draft.tags,
        );
        existing.add(key);
        imported++;
        await repo.markDraftImported(draft.id, cardId);
      }
    }
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _busy = false;
    });
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已入库 $imported 张，跳过重复 $skipped 张')),
    );
  }
}
