import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/review/queue.dart';

QueueCandidate c(int id, {int dueDay = 0}) =>
    QueueCandidate(cardId: id, due: DateTime.utc(2026, 12, 1).add(Duration(days: dueDay)));

void main() {
  group('取卡决策表（§6.1）', () {
    test('总闸已满（R=0）不取卡', () {
      final plan = planQueue(
        reviewRemaining: 0,
        newRemaining: 20,
        sessionCap: 20,
        dueCards: [c(1), c(2)],
        newCards: [c(3), c(4)],
      );
      expect(plan.isEmpty, isTrue);
    });

    test('R=5、到期旧卡 5 张 → 只取 5 张旧卡，新卡 0', () {
      final plan = planQueue(
        reviewRemaining: 5,
        newRemaining: 10,
        sessionCap: 20,
        dueCards: [c(1), c(2), c(3), c(4), c(5)],
        newCards: [c(6), c(7), c(8)],
      );
      expect(plan.dueCardIds.length, 5);
      expect(plan.newCardIds, isEmpty);
    });

    test('R=5、到期旧卡 2 张 → 旧卡 2 + 新卡 3', () {
      final plan = planQueue(
        reviewRemaining: 5,
        newRemaining: 10,
        sessionCap: 20,
        dueCards: [c(1), c(2)],
        newCards: [c(3), c(4), c(5), c(6)],
      );
      expect(plan.dueCardIds, [1, 2]);
      expect(plan.newCardIds.length, 3);
      expect(plan.total, 5);
    });

    test('R=10、新卡子闸已满（newRemaining=0）、旧卡 4 张 → 只取 4 张', () {
      final plan = planQueue(
        reviewRemaining: 10,
        newRemaining: 0,
        sessionCap: 20,
        dueCards: [c(1), c(2), c(3), c(4)],
        newCards: [c(5)],
      );
      expect(plan.dueCardIds.length, 4);
      expect(plan.newCardIds, isEmpty);
    });

    test('空队列时全取新卡，受 sessionCap 限制', () {
      final plan = planQueue(
        reviewRemaining: 200,
        newRemaining: 20,
        sessionCap: 20,
        dueCards: const [],
        newCards: List.generate(30, (i) => c(i + 1)),
      );
      expect(plan.dueCardIds, isEmpty);
      expect(plan.newCardIds.length, 20);
    });

    test('到期旧卡按 due 升序（最早到期优先）', () {
      final plan = planQueue(
        reviewRemaining: 3,
        newRemaining: 0,
        sessionCap: 3,
        dueCards: [c(3, dueDay: 5), c(1, dueDay: 1), c(2, dueDay: 3)],
        newCards: const [],
      );
      expect(plan.dueCardIds, [1, 2, 3]);
    });

    test('会话上限小于总闸剩余时按 sessionCap 截断', () {
      final plan = planQueue(
        reviewRemaining: 50,
        newRemaining: 50,
        sessionCap: 8,
        dueCards: List.generate(10, (i) => c(i + 1)),
        newCards: List.generate(10, (i) => c(100 + i)),
      );
      expect(plan.total, 8);
      expect(plan.dueCardIds.length, 8);
    });
  });
}
