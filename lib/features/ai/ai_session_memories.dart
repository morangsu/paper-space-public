part of 'ai_session_page.dart';

extension _AiMemoriesExt on _AiSessionPageState {
  Widget _sessionMemories(PaperTheme t) {
    final sessionMemories = _memories
        .where((m) => m.scope == AiMemoryScope.session)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
          child: Text(
            '会话记忆（本会话专属，与全局记忆独立）',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ),
        if (sessionMemories.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              '还没有。在消息下点「记下来」即可添加。',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
          ),
        for (final m in sessionMemories)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            title: Text(m.title, style: const TextStyle(fontSize: 13)),
            subtitle: Text(
              m.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: m.enabled,
                  onChanged: (v) async {
                    await ref
                        .read(aiRepositoryProvider)
                        .updateMemory(
                          AiMemory(
                            id: m.id,
                            scope: m.scope,
                            sessionId: m.sessionId,
                            title: m.title,
                            content: m.content,
                            enabled: v,
                            createdAt: m.createdAt,
                            updatedAt: m.updatedAt,
                          ),
                        );
                    await _refreshMemories();
                  },
                ),
                IconButton(
                  tooltip: '删除这条记忆',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await ref.read(aiRepositoryProvider).deleteMemory(m.id);
                    await _refreshMemories();
                  },
                  icon: Icon(Icons.close, size: 16, color: t.colors.text3),
                ),
              ],
            ),
            onTap: () => _editMemory(m),
          ),
      ],
    );
  }

  Future<void> _refreshMemories() async {
    final memories = await ref
        .read(aiRepositoryProvider)
        .listMemories(sessionId: widget.sessionId);
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() => _memories = memories);
  }

}
