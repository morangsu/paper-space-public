import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../review/mix_review.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 设置 · 学习参数 · 混合复习（v3.0.1 契约 §2.6）。
///
/// 四种配额模式全给用户自选：「一天能做多少张」没有唯一正确答案。
/// 默认 B（独立上限 50）——它不占用各科额度，做完混合回单科不会发现额度没了。
class MixQuotaSettingsBlock extends ConsumerStatefulWidget {
  const MixQuotaSettingsBlock({super.key});

  @override
  ConsumerState<MixQuotaSettingsBlock> createState() =>
      _MixQuotaSettingsBlockState();
}

class _MixQuotaSettingsBlockState extends ConsumerState<MixQuotaSettingsBlock> {
  MixSettings _settings = MixSettings.defaults;
  final _limit = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await ref.read(mixSettingsStoreProvider).load();
    if (!mounted) return;
    setState(() {
      _settings = s;
      _limit.text = s.dailyLimit.toString();
      _loaded = true;
    });
  }

  Future<void> _save(MixSettings next) async {
    setState(() => _settings = next);
    await ref.read(mixSettingsStoreProvider).save(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '混合复习',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '一次复习多个科目时，本次能取多少张卡（混合复习 ≥2 个科目有到期卡才出现入口）。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 10),
          SegmentedButton<MixQuotaMode>(
            segments: [
              for (final m in MixQuotaMode.values)
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {_settings.mode},
            showSelectedIcon: false,
            onSelectionChanged: (value) {
              final next = value.first;
              if (next == _settings.mode) return;
              _save(_settings.copyWith(mode: next));
            },
          ),
          const SizedBox(height: 8),
          Text(
            _settings.mode.hint,
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          // 只有模式 B 用得上「每日上限」这个数字。
          if (_settings.mode == MixQuotaMode.independent) ...[
            const SizedBox(height: 12),
            NativeTextField(
              controller: _limit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '混合复习每日上限',
                helperText: '不占用各科额度；填 0 表示不限',
                isDense: true,
              ),
              onChanged: (raw) {
                final parsed = int.tryParse(raw.trim());
                if (parsed == null) return;
                _save(_settings.copyWith(dailyLimit: parsed));
              },
            ),
          ],
          const SizedBox(height: 8),
          if (_settings.mode == MixQuotaMode.independent)
            Text(
              '模式 B 不占用各科额度：做完混合复习再回单科，单科名额还在。'
              '但「今日复习」数字照常累加，统计口径不变。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
        ],
      ),
    );
  }
}
