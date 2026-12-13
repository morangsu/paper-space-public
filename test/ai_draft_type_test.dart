import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/cards/models.dart';

void main() {
  late AppDatabase db;
  late DriftAiRepository repo;

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftAiRepository(db);
  });
  tearDown(() async => db.close());

  test('不传 fields 时按 basic 兜底，老调用点行为不变', () async {
    final draft = await repo.addDraft(front: 'F', back: 'B');
    expect(draft.modelType, NoteModelType.basic);
    expect(draft.fields['front'], 'F');
    expect(draft.fields['back'], 'B');
  });

  test('填空草稿保留原始标记，并给出去重用的纯文本', () async {
    const text = '駅{{c1::へ}}行きます。';
    final draft = await repo.addDraft(
      front: '駅へ行きます',
      back: text,
      modelType: NoteModelType.cloze,
      fields: {'text': text},
    );
    expect(draft.modelType, NoteModelType.cloze);
    expect(draft.clozeText, text);

    final reloaded = (await repo.listDrafts()).first;
    expect(reloaded.modelType, NoteModelType.cloze);
    expect(reloaded.clozeText, text);
  });

  test('选择草稿能带出题干、选项与正确项', () async {
    final draft = await repo.addDraft(
      front: '哪个是供能细胞器？',
      back: '',
      modelType: NoteModelType.choice,
      fields: {
        'question': '哪个是供能细胞器？',
        'options': ['线粒体', '核糖体', '高尔基体'],
        'answer': 0,
      },
    );
    expect(draft.choiceQuestion, '哪个是供能细胞器？');
    expect(draft.choiceOptions, ['线粒体', '核糖体', '高尔基体']);
    expect(draft.choiceAnswer, 0);
  });

  test('三种卡型可以同时存在且各自读回正确', () async {
    await repo.addDraft(front: 'A', back: 'B');
    await repo.addDraft(
      front: 'C',
      back: '',
      modelType: NoteModelType.cloze,
      fields: {'text': 'x{{c1::y}}z'},
    );
    await repo.addDraft(
      front: 'Q',
      back: '',
      modelType: NoteModelType.choice,
      fields: {
        'question': 'Q',
        'options': ['a', 'b'],
        'answer': 1,
      },
    );

    final drafts = await repo.listDrafts();
    expect(drafts, hasLength(3));
    final types = drafts.map((d) => d.modelType).toSet();
    expect(types, {
      NoteModelType.basic,
      NoteModelType.cloze,
      NoteModelType.choice,
    });
  });
}
