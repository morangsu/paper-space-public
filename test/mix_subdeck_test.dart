import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// v3.9 补齐 V3.3 遗留：**混合复习与子科目叠加**。
///
/// 原先 `startMixedSession` 按 `deck_id = ?` 精确匹配取卡，
/// 父科目参与混合时，子科目里的卡一张都进不来；
/// 而单科复习从 v3.3 起就用 scopeIds 合并子科目了。
/// 两个入口语义不一致，V3.3 验收里记作「未验证」。
///
/// 注意「父 + 子算几个参与科目」：**算 1 个**。
/// 用户视角里父科目就是「这个科目（全部）」，所以契约 §2.2 的
/// 「≥2 个科目有到期卡」按**顶层选择项**数，不按展开后的 deck 数。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 14, 3);

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftReviewRepository(db);
  });
  tearDown(() async => db.close());

  Future<int> newDeck(String name, {int? parentId, int sessionCap = 20}) => db
      .into(db.decks)
      .insert(
        DecksCompanion.insert(
          name: name,
          createdAt: 1000,
          parentId: Value(parentId),
          configJson: Value(
            '{"session_cap": $sessionCap, "review_per_day": 200, "new_per_day": 20}',
          ),
        ),
      );

  Future<int> dueCard(int deckId, {int ord = 0}) async {
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f","back":"b"}',
            source: 'test',
            createdAt: 1000,
            updatedAt: 1000,
            uid: Value('uid-$deckId-$ord'),
          ),
        );
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: ord,
            state: 2,
            due: now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
          ),
        );
  }

  test('不传 scopeOfDeck：子科目的卡进不来（旧语义，作为对照）', () async {
    final parent = await newDeck('日语');
    final child = await newDeck('N2', parentId: parent);
    final other = await newDeck('英语');
    // 父科目自己也要有卡，否则它不算「有到期卡的科目」，
    // 参与项只剩英语一个，混合入口本就不该给会话。
    await dueCard(parent);
    final childCard = await dueCard(child);
    final otherCard = await dueCard(other);

    final session = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(),
      mixDecks: [parent, other],
    );
    expect(session, isNotNull);
    expect(
      session!.cardIds,
      isNot(contains(childCard)),
      reason: '旧语义：父科目参与时只按 deck_id 精确取，子科目卡片进不来',
    );
    expect(session.cardIds, contains(otherCard));
  });

  test('传 scopeOfDeck：父科目参与混合时，子科目的卡一起进来', () async {
    final parent = await newDeck('日语');
    final child = await newDeck('N2', parentId: parent);
    final other = await newDeck('英语');
    final childCard = await dueCard(child);
    final otherCard = await dueCard(other);

    final session = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(),
      mixDecks: [parent, other],
      scopeOfDeck: (id) => id == parent ? [parent, child] : [id],
    );
    expect(session, isNotNull);
    expect(
      session!.cardIds,
      containsAll(<int>[childCard, otherCard]),
      reason: '父科目的 scope 含子科目，子科目的卡必须一起进来',
    );
  });

  test('父 + 子只算 1 个参与科目：单靠它们不够开混合', () async {
    final parent = await newDeck('日语');
    final child = await newDeck('N2', parentId: parent);
    await dueCard(child); // 只有子科目有卡

    final session = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(),
      mixDecks: [parent],
      scopeOfDeck: (id) => id == parent ? [parent, child] : [id],
    );
    expect(
      session,
      isNull,
      reason: '父+子是一个选择项，只有 1 个参与科目 → 契约 §2.2 要求 ≥2',
    );
  });

  test('不同父科目下的子科目互不串味', () async {
    final jp = await newDeck('日语');
    final jpN2 = await newDeck('N2', parentId: jp);
    final en = await newDeck('英语');
    final enCet6 = await newDeck('CET6', parentId: en);

    final jpCard = await dueCard(jpN2);
    final enCard = await dueCard(enCet6);

    final session = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(),
      mixDecks: [jp, en],
      scopeOfDeck: (id) {
        if (id == jp) return [jp, jpN2];
        if (id == en) return [en, enCet6];
        return [id];
      },
    );
    expect(session, isNotNull);
    expect(
      session!.cardIds,
      containsAll(<int>[jpCard, enCard]),
      reason: '两个科目的子科目卡都要进来',
    );
  });
}
