import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'notification_permission.dart';
import 'reminder_settings.dart';

/// /settings/reminder —— 复习提醒（v3.12）。
///
/// 三件事要在界面上说清楚，否则用户会以为是 bug：
///   1. 为什么默认关（不给理由的 App 很像在耍流氓）
///   2. 没授权通知时怎么办（直接给一个重新申请的按钮）
///   3. 今天没卡就不会响（用户看到「已开启」但今晚没响，得知道原因）
class ReminderPage extends ConsumerStatefulWidget {
  const ReminderPage({super.key});

  @override
  ConsumerState<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends ConsumerState<ReminderPage> {
  ReminderSettings _settings = const ReminderSettings();
  bool _loading = true;
  bool _busy = false;
  bool? _permission;
  int _dueCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(reminderSettingsRepositoryProvider);
    final svc = ref.read(reminderServiceProvider);
    final s = await repo.load();
    // 权限查询失败不能把页面卡住。
    bool? perm;
    var due = 0;
    try {
      perm = await const NotificationPermission().isGranted();
      due = await svc.dueTodayCount();
    } on Object {
      perm = null;
    }
    if (!mounted) return;
    setState(() {
      _settings = s;
      _permission = perm;
      _dueCount = due;
      _loading = false;
    });
  }

  /// 保存并重排。任何改动后都走这一条，避免「开关开了但闹钟没排」。
  Future<void> _apply(ReminderSettings next) async {
    setState(() => _busy = true);
    final repo = ref.read(reminderSettingsRepositoryProvider);
    final svc = ref.read(reminderServiceProvider);
    try {
      await repo.save(next);
      final scheduled = await svc.reschedule(next);
      final perm = await const NotificationPermission().isGranted();
      final due = await svc.dueTodayCount();
      if (!mounted) return;
      setState(() {
        _settings = next;
        _permission = perm;
        _dueCount = due;
      });
      if (!mounted) return;
      final msg = !next.enabled
          ? '已关闭提醒'
          : scheduled
          ? '已设为每天 ${next.label} 提醒'
          : due <= 0
          ? '已保存，但今天没有到期卡片，今晚不会提醒'
          : '已保存，但通知权限未开启，可能收不到';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _settings.hour, minute: _settings.minute),
    );
    if (picked == null) return;
    await _apply(_settings.copyWith(hour: picked.hour, minute: picked.minute));
  }

  Future<void> _requestPermission() async {
    final granted = await const NotificationPermission().request();
    if (!mounted) return;
    setState(() => _permission = granted);
    // 授权状态变了，重排一次——刚才可能是因为没权限没排上。
    await _apply(_settings);
  }

  Future<void> _testNotification() async {
    final svc = ref.read(reminderServiceProvider);
    final due = await svc.dueTodayCount();
    if (!mounted) return;
    try {
      await svc.notifyNow(
        title: '该复习了',
        body: due == 1 ? '今天还有 1 张卡等你复习' : '今天还有 $due 张卡等你复习',
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('发送失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      appBar: AppBar(title: const Text('复习提醒')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                PaperCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          '每日提醒',
                          style: TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          '默认关闭。到一个时间点，如果今天还有到期卡片，就提醒你复习。',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.6,
                            color: t.colors.hint,
                          ),
                        ),
                        value: _settings.enabled,
                        onChanged: _busy
                            ? null
                            : (v) => _apply(_settings.copyWith(enabled: v)),
                      ),
                      const Divider(height: 20),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('提醒时间', style: TextStyle(fontSize: 13)),
                        trailing: Text(
                          _settings.label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: t.colors.accentStrong,
                          ),
                        ),
                        // 不在 _busy 时禁用：_busy 只在「保存 + 重排」那一瞬间为真，
                        // 而用户经常是「刚开开关就立刻改时间」，禁用会让点击静默失效
                        // （真机踩到过：点了没反应，以为坏了）。
                        onTap: _pickTime,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_permission == false) ...[
                  PaperCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '通知权限未开启',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: t.colors.danger,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '系统里没给通知权限，到点也弹不出来。',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.6,
                            color: t.colors.hint,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _busy ? null : _requestPermission,
                          child: const Text('去开启'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                PaperCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '当前状态',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: t.colors.text2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _dueCount > 0
                            ? '今天有 $_dueCount 张卡到期，会在 ${_settings.label} 提醒。'
                            : '今天没有到期卡片，今晚不会提醒（这是预期行为）。',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.7,
                          color: t.colors.text2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // 「试一下」：不用等到设定时刻就知道通知长什么样、
                      // 声音/权限链路是否通。这是真机排障最省时间的一个按钮。
                      OutlinedButton(
                        onPressed: _busy ? null : _testNotification,
                        child: const Text('试一下'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '提醒只在「今天确实有到期卡片」时发送。清空队列后不会再来打扰。',
                  style: TextStyle(fontSize: 11, height: 1.7, color: t.colors.hint),
                ),
              ],
            ),
    );
  }
}
