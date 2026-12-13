import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import 'prompt_store.dart';

/// 能力入口（契约 §2.4 / §3.5 AI 区）。
///
/// 这里只存**标识与标题**；提示词正文从 [PromptStore] 读，
/// 用户在设置里改过的版本会覆盖出厂默认。
enum AiAskKind {
  explain('解释这张卡'),
  similar('生成相似卡'),
  simplify('简化表述'),
  gapCheck('查缺补漏');

  const AiAskKind(this.label);

  final String label;

  /// 提示词在 PromptStore 里的键。
  String get promptId => name;

  /// 出厂默认（设置页用来展示「恢复默认」的对照）。
  String get defaultPrompt => PromptStore.defaults[promptId] ?? '';
}

/// 开会话并把卡片带进去（卡库 / 复习页 / 卡片详情的「问 AI」都走这里）。
///
/// 卡片通过路由 `?cards=1,2` 传给会话页：那里统一做召回与「本次带上 N 张」提示。
/// 返回新建的会话 id（失败时为 null）。
Future<int?> startAiSessionWithCards(
  BuildContext context,
  WidgetRef ref, {
  required List<int> cardIds,
  String? title,
  AiAskKind? ask,
}) async {
  if (cardIds.isEmpty) return null;
  final repo = ref.read(aiRepositoryProvider);
  final session = await repo.createSession(
    title: title ?? ask?.label ?? '带卡提问',
  );
  if (!context.mounted) return session.id;
  final cards = cardIds.join(',');
  final query = StringBuffer('?cards=$cards');
  if (ask != null) {
    // 提示词可能被用户改过，所以运行时读，不能编成常量。
    final prompt = await ref.read(promptStoreProvider).load(ask.promptId);
    if (!context.mounted) return session.id;
    query.write('&ask=${Uri.encodeComponent(prompt)}');
  }
  context.push('/ai/session/${session.id}$query');
  return session.id;
}
