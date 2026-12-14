import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/settings/export_service.dart';
import 'package:paper_space/features/settings/restore_service.dart';

/// v3.8 契约 §2.16：收藏。
///
/// 收藏是**纯标记**，这条测试要守住三件事：
///   1. 能来回切，且只影响 starred 一列
///   2. 不碰 due / state / last_review —— 收藏不能偷偷改调度
///   3. 进得了备份，恢复后还在
void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftDeckRepository decks;
  late int deckId;
  late int cardId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    decks = DriftDeckRepository(db);
    deckId = (await decks.createDeck('收藏科目')).id;
    cardId = await cards.createBasicCard(
      deckId: deckId,
      front: '代代花',
      back: '理气宽胸',
    );
  });

  tearDown(() async => db.close());

  Future<Map<String, Object?>> rawCard() async {
    final rows = await db.customSelect(
      'SELECT starred, due, state, last_review, reps '
      'FROM cards WHERE id = ?',
      variables: [Variable.withInt(cardId)],
    ).get();
    final r = rows.first;
    return {
      'starred': r.read<int>('starred'),
      'due': r.read<int>('due'),
      'state': r.read<int>('state'),
      'last_review': r.read<int?>('last_review'),
      'reps': r.read<int>('reps'),
    };
  }

  test('收藏 → 取消收藏，只动 starred', () async {
    final before = await rawCard();
    expect(before['starred'], 0, reason: '新建的卡默认未收藏');

    final starred = await cards.toggleStar(cardId);
    expect(starred, isTrue);
    final after = await rawCard();
    expect(after['starred'], 1);
    // 调度字段一个都不能变。
    expect(after['due'], before['due'], reason: '收藏不能改 due');
    expect(after['state'], before['state'], reason: '收藏不能改 state');
    expect(after['reps'], before['reps'], reason: '收藏不算复习');
    expect(after['last_review'], before['last_review']);

    final unstarred = await cards.toggleStar(cardId);
    expect(unstarred, isFalse);
    expect((await rawCard())['starred'], 0);
  });

  test('CardItem 带上 starred，列表能读到', () async {
    await cards.toggleStar(cardId);
    final list = await cards.listCards(deckId: deckId);
    expect(list.single.starred, isTrue);
    final found = await cards.findCard(cardId);
    expect(found!.starred, isTrue);
  });

  test('收藏的卡照常进复习队列（不是「保留别到期」）', () async {
    await cards.toggleStar(cardId);
    final list = await cards.listCards(deckId: deckId);
    expect(list, hasLength(1), reason: '收藏不隐藏、不跳过');
    expect(list.single.isDue, isTrue, reason: '收藏不影响到期');
  });

  test('收藏随备份导出，恢复到空库后还在', () async {
    await cards.toggleStar(cardId);
    final pkg = await ExportService(db).buildPackage();
    final backupCards = (pkg['cards'] as List).cast<Map<String, dynamic>>();
    expect(backupCards.single['starred'], 1, reason: '备份必须带 starred 列');

    final fresh = AppDatabase.inMemory();
    addTearDown(fresh.close);
    await RestoreService(fresh).apply(pkg);
    final restored = await fresh
        .customSelect('SELECT starred FROM cards')
        .getSingle();
    expect(restored.read<int>('starred'), 1, reason: '恢复后收藏不能丢');
  });

  test('旧包（没有 starred 列）恢复后视为未收藏', () async {
    final pkg = await ExportService(db).buildPackage();
    // 模拟 format 4 的包：cards 行里没有 starred。
    // 注意不能就地 remove —— drift 读出来的行是只读 Map。
    final legacyCards = [
      for (final row in (pkg['cards'] as List).cast<Map<String, dynamic>>())
        {
          for (final entry in row.entries)
            if (entry.key != 'starred') entry.key: entry.value,
        },
    ];
    pkg['cards'] = legacyCards;
    final fresh = AppDatabase.inMemory();
    addTearDown(fresh.close);
    await RestoreService(fresh).apply(pkg);
    final restored = await fresh
        .customSelect('SELECT starred FROM cards')
        .getSingle();
    expect(restored.read<int>('starred'), 0);
    expect(
      legacyCards.first.containsKey('starred'),
      isFalse,
      reason: '前提：这份包确实缺 starred 列',
    );
  });
}
