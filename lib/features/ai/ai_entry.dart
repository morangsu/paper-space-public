import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';

/// 能力入口 → 预填的提问（契约 §2.4 / §3.5 AI 区）。
enum AiAskKind {
  explain('解释这张卡', '请把这张卡讲清楚：先说明它想考什么，再补充为什么是这样。'),
  similar('生成相似卡', '照着这张卡再出两张同知识点的变体，正面提问、背面答案。'),
  simplify('简化表述', '把这张卡的内容用更好懂的话重写一遍，保持知识点不变。'),
  gapCheck('查缺补漏', '看看这些卡，指出我没覆盖到的相关知识点。');

  const AiAskKind(this.label, this.prompt);

  final String label;
  final String prompt;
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
    query.write('&ask=${Uri.encodeComponent(ask.prompt)}');
  }
  context.push('/ai/session/${session.id}$query');
  return session.id;
}
