import 'practice_models.dart';

/// 刷题错题弱点类型（v3.23）。
///
/// 只根据本机已有的作答统计做确定性分类，不依赖 AI 或额外数据：
/// - 反复错：累计答错至少 3 次；
/// - 回生：累计答对至少 2 次，但最近一次答错；
/// - 易忘：作答至少 2 次且错误率不低于 50%；
/// - 新错：只作答过 1 次且答错；
/// - 偶错：其余仍在错题本里的题（历史正确率较高）。
///
/// 分类优先级按上面的顺序；手动标记为已掌握的题（wrongCleared）
/// 与未答错过的题不属于任何弱点。
enum PracticeWeaknessType {
  repeated('repeated', '反复错', '累计答错 3 次及以上'),
  regressed('regressed', '回生', '曾经答对至少 2 次，最近一次答错'),
  fragile('fragile', '易忘', '作答至少 2 次，错误率不低于 50%'),
  newWrong('new_wrong', '新错', '只作答过 1 次且答错'),
  occasional('occasional', '偶错', '其余错题（历史正确率较高）');

  const PracticeWeaknessType(this.wire, this.label, this.description);

  final String wire;
  final String label;
  final String description;

  static PracticeWeaknessType? fromWire(String? value) {
    for (final type in PracticeWeaknessType.values) {
      if (type.wire == value) return type;
    }
    return null;
  }
}

class PracticeWeaknessSummary {
  const PracticeWeaknessSummary({required this.type, required this.count});

  final PracticeWeaknessType type;
  final int count;
}

/// 返回一道错题的弱点类型；没有错题或已手动标记掌握时返回 null。
PracticeWeaknessType? classifyPracticeWeakness(PracticeQuestionStats stats) {
  if (stats.wrong <= 0 || stats.wrongCleared) return null;
  if (stats.wrong >= 3) return PracticeWeaknessType.repeated;
  if (stats.correct >= 2 && stats.lastCorrect == false) {
    return PracticeWeaknessType.regressed;
  }
  if (stats.attempts >= 2 && stats.wrong * 2 >= stats.attempts) {
    return PracticeWeaknessType.fragile;
  }
  if (stats.attempts <= 1) return PracticeWeaknessType.newWrong;
  return PracticeWeaknessType.occasional;
}

/// 按弱点类型汇总当前题库（或指定章节）的错题数量。
List<PracticeWeaknessSummary> buildPracticeWeaknessSummaries(
  PracticeBank bank,
  PracticeData data, {
  String? chapter,
}) {
  final counts = <PracticeWeaknessType, int>{
    for (final type in PracticeWeaknessType.values) type: 0,
  };
  for (final question in bank.questions) {
    if (!question.isObjective) continue;
    if (chapter != null && question.chapter != chapter) continue;
    final type = classifyPracticeWeakness(data.statsFor(bank.id, question.id));
    if (type != null) counts[type] = (counts[type] ?? 0) + 1;
  }
  return [
    for (final type in PracticeWeaknessType.values)
      PracticeWeaknessSummary(type: type, count: counts[type] ?? 0),
  ];
}

/// 供练习页按弱点筛选：同一套分类规则，避免 UI 与统计口径漂移。
bool matchesPracticeWeakness(
  PracticeQuestion question,
  PracticeData data,
  String bankId,
  PracticeWeaknessType type,
) {
  if (!question.isObjective) return false;
  return classifyPracticeWeakness(data.statsFor(bankId, question.id)) == type;
}
