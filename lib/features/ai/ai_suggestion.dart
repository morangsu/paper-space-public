import 'package:material_ui/material_ui.dart';

import '../decks/models.dart';
import '../stats/stats_repository.dart';

/// 总览页「AI 建议」的一条建议。
///
/// 注意：这里**不调用云端**。总览页每次进都要出结果，走网络既慢又花钱；
/// 所以先按本地数据给出确定性的建议，用户点「问问 AI」再带卡片进攻略会话。
/// 这与契约「AI 只产草稿、默认离线」一致。
class AiSuggestion {
  const AiSuggestion({
    required this.headline,
    required this.detail,
    required this.icon,
    this.actionLabel,
    this.actionLocation,
  });

  /// 一句话结论（加粗显示）。
  final String headline;

  /// 一到两句解释。
  final String detail;

  final IconData icon;

  /// 建议的动作按钮（可空：纯提示时不给按钮）。
  final String? actionLabel;
  final String? actionLocation;
}

/// 按本地统计规则挑一条最该做的事。
///
/// 优先级是按「今天做什么最划算」排的，不是按数据大小：
/// 1. 有重学卡 → 先清掉（遗忘最多）
/// 2. 连续天数将断（今天还没复习但有历史）→ 保连续性
/// 3. 有学习中卡 → 这批最容易忘
/// 4. 未来 3 天堆压 → 提前消化
/// 5. 新卡够多 → 可以多学点
/// 6. 都很平稳 → 给正向确认
AiSuggestion buildAiSuggestion({
  required StatsSnapshot data,
  required int dueToday,
  Deck? deck,
}) {
  final today = data.days.isEmpty ? null : data.days.last;
  final todayTotal = today?.total ?? 0;
  final accuracy = todayTotal == 0 ? null : 1 - today!.again / todayTotal;

  if (data.relearning > 0) {
    return AiSuggestion(
      headline: '先清掉 ${data.relearning} 张重学卡',
      detail: '重学卡是遗忘过一轮的，放着会继续掉可提取性。今天优先过一遍，比学新卡划算。',
      icon: Icons.restart_alt,
      actionLabel: '去复习',
      actionLocation: '/review',
    );
  }

  if (data.streak > 0 && todayTotal == 0) {
    return AiSuggestion(
      headline: '连续 ${data.streak} 天，今天还没开张',
      detail: '哪怕只过 5 张也能接上连续天数；断一次的代价比多学 20 张更大。',
      icon: Icons.local_fire_department_outlined,
      actionLabel: '开始复习',
      actionLocation: '/review',
    );
  }

  if (data.learning > 0) {
    return AiSuggestion(
      headline: '${data.learning} 张还在学习中',
      detail: '学习中的卡间隔只有小时级，今天不推进就会退回新卡状态，之前的力气白费。',
      icon: Icons.timelapse_outlined,
      actionLabel: '推进学习',
      actionLocation: '/review',
    );
  }

  final soon = _dueWithin3Days(data);
  if (soon > 0 && dueToday > 0 && soon > dueToday * 2) {
    return AiSuggestion(
      headline:
          '未来 3 天有 $soon 张要到期，是今天的 ${(soon / dueToday).toStringAsFixed(1)} 倍',
      detail: '今天的量不大，但后面堆起来了。多学一点，把峰值摊平。',
      icon: Icons.trending_up,
      actionLabel: '多学一点',
      actionLocation: '/review',
    );
  }

  if (data.newCards >= 10 && dueToday < 20) {
    return AiSuggestion(
      headline: '今天还有余量，可以加学新卡',
      detail: '到期只有 $dueToday 张，新卡池还有 ${data.newCards} 张。趁状态好推进一批。',
      icon: Icons.add_card_outlined,
      actionLabel: '学新卡',
      actionLocation: '/review',
    );
  }

  if (accuracy != null && accuracy < 0.7 && todayTotal >= 5) {
    return AiSuggestion(
      headline: '今天正确率 ${(accuracy * 100).round()}%，偏低',
      detail: '连续答错通常说明这批卡难度高于当前水平。可以调低新卡上限，或先用 AI 拆解几张难卡。',
      icon: Icons.insights_outlined,
      actionLabel: '看统计',
      actionLocation: '/stats',
    );
  }

  return AiSuggestion(
    headline: dueToday > 0 ? '节奏正常，按计划推进' : '今天没有待办，状态很稳',
    detail: deck == null
        ? '到期与正确率都在正常区间。'
        : '「${deck.name}」的到期与正确率都在正常区间，保持现在的节奏就行。',
    icon: Icons.check_circle_outline,
    actionLabel: dueToday > 0 ? '去复习' : null,
    actionLocation: dueToday > 0 ? '/review' : null,
  );
}

/// 未来 3 天（不含今天）的到期总量；数据不足时按 0 处理。
int _dueWithin3Days(StatsSnapshot data) {
  if (data.dueNext7.length < 2) return 0;
  var sum = 0;
  for (var i = 1; i < data.dueNext7.length && i <= 3; i++) {
    sum += data.dueNext7[i].count;
  }
  return sum;
}
