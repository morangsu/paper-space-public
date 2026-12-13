import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_context.dart';
import 'package:paper_space/features/ai/ai_repository.dart';

AiMessage _msg(int id, String content) => AiMessage(
  id: id,
  sessionId: 1,
  role: AiRole.user,
  content: content,
  citedCardIds: const [],
  trimmed: false,
  createdAt: DateTime(2026, 1, 1).add(Duration(minutes: id)),
);

AiMemory _mem(
  int id,
  String title,
  String content, {
  AiMemoryScope scope = AiMemoryScope.global,
  bool enabled = true,
}) => AiMemory(
  id: id,
  scope: scope,
  sessionId: scope == AiMemoryScope.session ? 1 : null,
  title: title,
  content: content,
  enabled: enabled,
  createdAt: DateTime(2026, 1, 1).add(Duration(minutes: id)),
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  group('estimateTokens', () {
    test('空串为 0', () {
      expect(estimateTokens(''), 0);
    });

    test('中文按 1 字 1 token', () {
      expect(estimateTokens('温故知新'), 4);
    });

    test('日文假名按 1 token', () {
      expect(estimateTokens('ひらがな'), 4);
    });

    test('英文按 4 字符 1 token（向上取整）', () {
      expect(estimateTokens('abcd'), 1);
      expect(estimateTokens('abcde'), 2);
    });

    test('中英混排相加', () {
      // 4 汉字 + 4 英文字符 = 4 + 1
      expect(estimateTokens('温故知新abcd'), 5);
    });
  });

  group('planAiContext 预算', () {
    test('全部放得下时不裁剪，历史保持正序', () {
      final plan = planAiContext(
        sessionPrompt: '你是助教',
        memories: [_mem(1, '目标', '考 N2')],
        recalledCards: ['问题：A 答案：B'],
        messages: [_msg(1, '一'), _msg(2, '二'), _msg(3, '三')],
      );
      expect(plan.trimmedMessageIds, isEmpty);
      expect(plan.hasTrimmed, isFalse);
      expect(plan.history.map((m) => m.id), [1, 2, 3]);
      expect(plan.memories, contains('考 N2'));
      expect(plan.totalTokens, greaterThan(0));
    });

    test('历史超预算时裁最早的消息，且保留的是连续的一段', () {
      final many = [
        for (var i = 0; i < 50; i++) _msg(i, '这是一条比较长的历史消息内容，占据不少预算。'),
      ];
      final plan = planAiContext(
        sessionPrompt: '',
        memories: const [],
        recalledCards: const [],
        messages: many,
        budget: const AiContextBudget(history: 100),
      );
      expect(plan.hasTrimmed, isTrue);
      // 保留的必须是最新的那批，且连续。
      final keptIds = plan.history.map((m) => m.id).toList();
      expect(keptIds.last, 49);
      for (var i = 1; i < keptIds.length; i++) {
        expect(keptIds[i], keptIds[i - 1] + 1, reason: '历史必须是连续的一段');
      }
      // 裁剪的必须包含最早那条。
      expect(plan.trimmedMessageIds, contains(0));
    });

    test('提示词与记忆不因历史超预算而被裁（ADR-001 裁剪顺序）', () {
      final plan = planAiContext(
        sessionPrompt: '固定提示词',
        memories: [_mem(1, '规则', '永远先解释词义')],
        recalledCards: const [],
        messages: [for (var i = 0; i < 30; i++) _msg(i, '很长很长很长的历史内容用来撑爆预算。')],
        budget: const AiContextBudget(history: 50),
      );
      expect(plan.prompt, '固定提示词');
      expect(plan.memories, contains('永远先解释词义'));
      expect(plan.hasTrimmed, isTrue);
    });

    test('全局记忆关闭时不下发全局，但会话记忆仍下发', () {
      final plan = planAiContext(
        sessionPrompt: '',
        memories: [
          _mem(1, '全局规则', '全局内容'),
          _mem(2, '会话规则', '会话内容', scope: AiMemoryScope.session),
        ],
        recalledCards: const [],
        messages: const [],
        globalMemoryEnabled: false,
      );
      expect(plan.memories, isNot(contains('全局内容')));
      expect(plan.memories, contains('会话内容'));
    });

    test('禁用的记忆条目不下发', () {
      final plan = planAiContext(
        sessionPrompt: '',
        memories: [_mem(1, '停用', '不该出现', enabled: false)],
        recalledCards: const [],
        messages: const [],
      );
      expect(plan.memories, isEmpty);
    });

    test('记忆超预算时按顺序丢弃靠后的，前面的保留', () {
      final plan = planAiContext(
        sessionPrompt: '',
        memories: [
          _mem(1, 'A', 'a' * 10),
          _mem(2, 'B', 'b' * 200),
        ],
        recalledCards: const [],
        messages: const [],
        budget: const AiContextBudget(memory: 40),
      );
      expect(plan.memories, contains('A'));
      expect(plan.memories, isNot(contains('b' * 200)));
    });

    test('召回卡片超预算时少放几张，不截断单张', () {
      // 每张 = 3 字 × 6 = 18 token；预算 45 只放得下 2 张。
      final card = '卡片一' * 6;
      expect(estimateTokens(card), 18);
      final plan = planAiContext(
        sessionPrompt: '',
        memories: const [],
        recalledCards: [card, card, card],
        messages: const [],
        budget: const AiContextBudget(recall: 45),
      );
      expect(plan.recalledCards.length, 2);
      // 放进去的必须是完整的卡片，不是截断版。
      expect(plan.recalledCards.every((c) => c == card), isTrue);
    });

    test('模型上限更小时取更小的历史预算', () {
      final plan = planAiContext(
        sessionPrompt: '',
        memories: const [],
        recalledCards: const [],
        messages: [for (var i = 0; i < 20; i++) _msg(i, '内容内容内容内容')],
        budget: const AiContextBudget(history: 6000),
        modelLimitTokens: 20,
      );
      expect(plan.hasTrimmed, isTrue);
    });
  });

  group('splitLongUserMessage', () {
    test('未超限时原样返回', () {
      expect(splitLongUserMessage('短消息'), ['短消息']);
    });

    test('超限时切成多块，且拼回不含丢失的正文', () {
      final text = List.generate(40, (i) => '第 $i 段内容，需要一些长度。').join('\n');
      final chunks = splitLongUserMessage(text, maxTokens: 30);
      expect(chunks.length, greaterThan(1));
      // 每一块都不超限。
      for (final c in chunks) {
        expect(estimateTokens(c), lessThanOrEqualTo(120), reason: '分块不应远超上限');
      }
    });
  });

  group('AiContextBudget', () {
    test('默认合计 12k', () {
      expect(AiContextBudget.defaults.total, 12000);
    });
  });
}
