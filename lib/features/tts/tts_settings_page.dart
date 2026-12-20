import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../review/review_input_mode.dart';
import '../settings/settings_repository.dart';
import 'azure_tts_engine.dart';
import 'sherpa_model_manager.dart';
import 'tts_models.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

class TtsSettingsPage extends ConsumerStatefulWidget {
  const TtsSettingsPage({super.key});

  @override
  ConsumerState<TtsSettingsPage> createState() => _TtsSettingsPageState();
}

class _TtsSettingsPageState extends ConsumerState<TtsSettingsPage> {
  late final TextEditingController _azureKeyController;
  late final TextEditingController _azureRegionController;
  late final TextEditingController _mirrorController;

  bool _hasAzureKey = false;
  bool _modelBusy = false;
  bool _modelError = false;
  double _modelProgress = 0;
  String? _modelMessage;
  int _modelPartialBytes = 0;
  TtsDownloadCancelToken? _downloadCancel;
  SherpaModelStatus? _modelStatus;
  bool _voicesLoading = false;
  bool _sampleBusy = false;
  int _voicesRequest = 0;
  List<TtsVoiceOption> _voices = const [];

  @override
  void initState() {
    super.initState();
    final settings =
        ref.read(settingsProvider).valueOrNull ?? const AppSettings();
    _azureKeyController = TextEditingController();
    _azureRegionController = TextEditingController(
      text: settings.ttsAzureRegion,
    );
    _mirrorController = TextEditingController(text: settings.ttsMirrorUrl);
    unawaited(_loadAzureKeyStatus());
    unawaited(_refreshModelStatus());
  }

  @override
  void dispose() {
    _azureKeyController.dispose();
    _azureRegionController.dispose();
    _mirrorController.dispose();
    super.dispose();
  }

  Future<void> _loadAzureKeyStatus() async {
    try {
      final key = await ref.read(ttsSecretStoreProvider).readAzureKey();
      if (!mounted) return;
      setState(() => _hasAzureKey = key?.trim().isNotEmpty == true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasAzureKey = false);
    }
  }

  Future<void> _refreshModelStatus() async {
    try {
      final manager = ref.read(sherpaModelManagerProvider);
      final status = await manager.status();
      final partial = await manager.partialDownloadBytes();
      if (!mounted) return;
      setState(() {
        _modelStatus = status;
        _modelPartialBytes = partial;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _modelStatus = SherpaModelStatus(
          installed: false,
          directory: '',
          error: '$e',
        ),
      );
    }
  }

  Future<void> _selectEngine(TtsEngineKind? kind) async {
    if (kind == null) return;
    final settings =
        ref.read(settingsProvider).valueOrNull ?? const AppSettings();
    if (kind.cloud && !settings.ttsCloudConsent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('开启云端朗读？'),
          content: const Text(
            '使用 Azure 朗读时，卡片文字会发送到 Microsoft 的服务，需要联网，并需要填写你自己的 Speech Key。敏感内容建议继续使用系统语音或本地 Kokoro。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('同意并开启'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await ref
          .read(settingsProvider.notifier)
          .mutate((s) => s.copyWith(ttsEngine: kind, ttsCloudConsent: true));
    } else {
      await ref
          .read(settingsProvider.notifier)
          .mutate((s) => s.copyWith(ttsEngine: kind));
    }
    if (!mounted) return;
    setState(() {
      _voicesRequest++;
      _voices = const [];
      _voicesLoading = false;
      _modelMessage = null;
      _modelError = false;
    });
  }

  Future<void> _loadVoices(
    TtsEngineKind kind, {
    bool announceSuccess = false,
  }) async {
    final request = ++_voicesRequest;
    setState(() {
      _voicesLoading = true;
      _voices = const [];
    });
    try {
      final voices = await ref.read(ttsServiceProvider).loadVoices(kind);
      if (!mounted || request != _voicesRequest) return;
      setState(() {
        _voices = voices;
        _voicesLoading = false;
      });
      if (voices.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('没有读到可用音色')));
      } else if (announceSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Azure 连接成功，读到 ${voices.length} 个音色')),
        );
      }
    } catch (e) {
      if (!mounted || request != _voicesRequest) return;
      setState(() => _voicesLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<bool> _saveAzure({bool quiet = false}) async {
    final key = _azureKeyController.text.trim();
    final region = _azureRegionController.text.trim();
    if (region.isNotEmpty && !isValidAzureRegion(region)) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Azure Region 格式不对（只允许字母、数字和连字符）'),
        ),
      );
      return false;
    }
    if (key.isNotEmpty) {
      await ref.read(ttsSecretStoreProvider).saveAzureKey(key);
    }
    await ref
        .read(settingsProvider.notifier)
        .mutate((s) => s.copyWith(ttsAzureRegion: region));
    if (!mounted) return false;
    _azureKeyController.clear();
    await _loadAzureKeyStatus();
    if (!mounted) return false;
    if (!quiet) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Azure 设置已保存（Key 不回显）')));
    }
    return true;
  }

  Future<void> _testAzure() async {
    if (_voicesLoading) return;
    final key = _azureKeyController.text.trim();
    if (key.isEmpty && !_hasAzureKey) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先填写 Speech Key')));
      return;
    }
    if (!await _saveAzure(quiet: true)) return;
    if (!mounted) return;
    await _loadVoices(TtsEngineKind.azure, announceSuccess: true);
  }

  Future<void> _clearAzureKey() async {
    await ref.read(ttsSecretStoreProvider).clearAzureKey();
    if (!mounted) return;
    setState(() => _hasAzureKey = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已清除 Azure Key')));
  }

  Future<void> _downloadModel() async {
    if (_modelBusy) return;
    final mirror = _mirrorController.text.trim();
    await ref
        .read(settingsProvider.notifier)
        .mutate((s) => s.copyWith(ttsMirrorUrl: mirror));
    if (!mounted) return;
    final cancelToken = TtsDownloadCancelToken();
    setState(() {
      _modelBusy = true;
      _modelProgress = 0;
      _modelError = false;
      _modelMessage = null;
      _downloadCancel = cancelToken;
    });
    try {
      await ref
          .read(sherpaModelManagerProvider)
          .download(
            mirrorUrl: mirror,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              if (!mounted || total <= 0) return;
              final progress = (received / total).clamp(0.0, 1.0);
              if ((progress * 100).floor() != (_modelProgress * 100).floor()) {
                setState(() => _modelProgress = progress);
              }
            },
          );
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelProgress = 1;
        _modelError = false;
        _modelMessage = '模型已下载并通过 SHA-256 校验';
      });
      await _refreshModelStatus();
    } on TtsDownloadCancelled {
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelError = false;
        _modelMessage = '已暂停下载；已保留进度，可点「继续下载」恢复';
      });
      await _refreshModelStatus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelError = true;
        _modelMessage = '$e';
      });
      await _refreshModelStatus();
    } finally {
      _downloadCancel = null;
    }
  }

  void _cancelDownload() {
    final token = _downloadCancel;
    token?.cancel();
    if (!mounted) return;
    setState(() {
      _downloadCancel = null;
      _modelMessage = '正在取消下载…';
    });
  }

  Future<void> _importModel() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final path = picked.first.path;
    if (path == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法读取所选模型包')));
      return;
    }
    if (!mounted) return;
    setState(() {
      _modelBusy = true;
      _modelProgress = 0;
      _modelError = false;
      _modelMessage = '正在校验并解压模型包...';
    });
    try {
      await ref.read(sherpaModelManagerProvider).importArchive(File(path));
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelProgress = 1;
        _modelError = false;
        _modelMessage = '模型包已导入并通过 SHA-256 校验';
      });
      await _refreshModelStatus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelError = true;
        _modelMessage = '$e';
      });
    }
  }

  Future<void> _deleteModel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除离线模型？'),
        content: const Text('只会删除纸间本机下载/导入的 Kokoro 模型，不影响卡片和设置。下次使用需要重新下载或导入。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _modelBusy = true;
      _modelError = false;
      _modelMessage = null;
    });
    try {
      await ref.read(sherpaModelManagerProvider).deleteModel();
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelProgress = 0;
        _modelError = false;
        _modelMessage = '模型已删除';
      });
      await _refreshModelStatus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _modelBusy = false;
        _modelError = true;
        _modelMessage = '$e';
      });
    }
  }

  Future<void> _sample() async {
    if (_sampleBusy) return;
    setState(() => _sampleBusy = true);
    try {
      await ref.read(ttsServiceProvider).speak('你好，我是纸间。');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _sampleBusy = false);
    }
  }

  Future<void> _clearCache() async {
    await ref.read(ttsServiceProvider).clearCache();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已清除朗读缓存')));
  }

  Widget _dropdown<T>({
    Key? key,
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      key: key,
      decoration: InputDecoration(labelText: label, isDense: true),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  List<DropdownMenuItem<String>> _voiceItems(String current, String autoLabel) {
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: '', child: Text(autoLabel)),
    ];
    var foundCurrent = current.isEmpty;
    for (final voice in _voices) {
      if (voice.id == current) foundCurrent = true;
      items.add(
        DropdownMenuItem(
          value: voice.id,
          child: Text(voice.label, overflow: TextOverflow.ellipsis),
        ),
      );
    }
    if (!foundCurrent) {
      items.add(
        DropdownMenuItem(
          value: current,
          child: Text('当前：$current', overflow: TextOverflow.ellipsis),
        ),
      );
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final controller = ref.read(settingsProvider.notifier);
    final t = PaperTheme.of(context);
    final engine = settings.ttsEngine;
    final modelInstalled = _modelStatus?.installed == true;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeader(title: '朗读与听写', showBack: true),
                Expanded(
                  child: ListView(
                    padding: contentPadding(context, bottom: 32),
                    children: [
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              key: const ValueKey('tts-enabled-switch'),
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                '启用朗读',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '默认关闭。开启后可在复习页手动朗读，也可按下面的设置自动朗读。',
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.6,
                                  color: t.colors.hint,
                                ),
                              ),
                              value: settings.ttsEnabled,
                              onChanged: (value) => controller.mutate(
                                (s) => s.copyWith(ttsEnabled: value),
                              ),
                            ),
                            Divider(color: t.colors.border),
                            _dropdown<TtsEngineKind>(
                              key: const ValueKey('tts-engine-dropdown'),
                              label: '语音引擎',
                              value: engine,
                              items: [
                                for (final kind in TtsEngineKind.values)
                                  DropdownMenuItem(
                                    value: kind,
                                    child: Text(kind.label),
                                  ),
                              ],
                              onChanged: _selectEngine,
                            ),
                            const SizedBox(height: 12),
                            _dropdown<String>(
                              key: const ValueKey('tts-locale-dropdown'),
                              label: '首选语言（系统语音 / 音色筛选）',
                              value: settings.ttsLocale == 'en-US'
                                  ? 'en-US'
                                  : 'zh-CN',
                              items: const [
                                DropdownMenuItem(
                                  value: 'zh-CN',
                                  child: Text('中文（zh-CN）'),
                                ),
                                DropdownMenuItem(
                                  value: 'en-US',
                                  child: Text('English (en-US)'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                controller.mutate(
                                  (s) => s.copyWith(ttsLocale: value),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Text(
                                  '语速',
                                  style: TextStyle(fontSize: 13),
                                ),
                                Expanded(
                                  child: Slider(
                                    key: const ValueKey('tts-rate-slider'),
                                    value: settings.ttsRate.clamp(0.5, 2.0),
                                    min: 0.5,
                                    max: 2.0,
                                    divisions: 15,
                                    label:
                                        '${settings.ttsRate.toStringAsFixed(1)}×',
                                    onChanged: (value) => controller.mutate(
                                      (s) => s.copyWith(ttsRate: value),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${settings.ttsRate.toStringAsFixed(1)}×',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: t.colors.hint,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: SwitchListTile(
                                    key: const ValueKey('tts-autoread-front'),
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      '正面显示后自动朗读',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                    value: settings.ttsAutoReadFront,
                                    onChanged: (value) => controller.mutate(
                                      (s) =>
                                          s.copyWith(ttsAutoReadFront: value),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: SwitchListTile(
                                    key: const ValueKey('tts-autoread-back'),
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      '翻面后自动朗读答案',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                    value: settings.ttsAutoReadBack,
                                    onChanged: (value) => controller.mutate(
                                      (s) => s.copyWith(ttsAutoReadBack: value),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '复习输入模式',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: t.colors.text2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '这里是全局默认；各科目可在「学习参数」里覆盖，复习页底部可快速切换。默写看题面输入答案，听写听语音输入内容；最后仍由你在四档里评分。',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            RadioGroup<ReviewInputMode>(
                              groupValue: settings.reviewInputMode,
                              onChanged: (value) {
                                if (value == null) return;
                                controller.mutate(
                                  (s) => s.copyWith(reviewInputMode: value),
                                );
                              },
                              child: Column(
                                children: [
                                  for (final mode in ReviewInputMode.values)
                                    RadioListTile<ReviewInputMode>(
                                      key: ValueKey('review-mode-${mode.wire}'),
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        mode.label,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                      subtitle: Text(
                                        mode == ReviewInputMode.listening &&
                                                !settings.ttsEnabled
                                            ? '需先开启朗读'
                                            : mode.description,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: t.colors.hint,
                                        ),
                                      ),
                                      value: mode,
                                      enabled:
                                          mode != ReviewInputMode.listening ||
                                          settings.ttsEnabled,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '引擎设置',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: t.colors.text2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              engine.cloud
                                  ? '云端引擎只有在你明确同意后才会发送文本；Key 只保存在本机安全存储。'
                                  : '系统语音不需要下载；Kokoro 模型不随 APK 打包，只有点击下载或导入后才安装。',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (engine.cloud) ...[
                              SwitchListTile(
                                key: const ValueKey('tts-cloud-consent'),
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  '我了解文本会发送到 Microsoft',
                                  style: TextStyle(fontSize: 13),
                                ),
                                value: settings.ttsCloudConsent,
                                onChanged: (value) => controller.mutate(
                                  (s) => s.copyWith(ttsCloudConsent: value),
                                ),
                              ),
                              if (!settings.ttsCloudConsent)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    '未确认前不会发起云端朗读。',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: t.colors.danger,
                                    ),
                                  ),
                                ),
                            ],
                            if (engine == TtsEngineKind.system) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: _dropdown<String>(
                                      label: '系统音色',
                                      value: settings.ttsSystemVoice,
                                      items: _voiceItems(
                                        settings.ttsSystemVoice,
                                        '自动（系统默认）',
                                      ),
                                      onChanged: (value) {
                                        if (value == null) return;
                                        final selected = _voices
                                            .where((v) => v.id == value)
                                            .toList();
                                        controller.mutate(
                                          (s) => s.copyWith(
                                            ttsSystemVoice: value,
                                            ttsLocale:
                                                selected.isNotEmpty &&
                                                    selected
                                                        .first
                                                        .locale
                                                        .isNotEmpty
                                                ? selected.first.locale
                                                : s.ttsLocale,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey(
                                      'tts-system-voices-refresh',
                                    ),
                                    tooltip: '读取系统音色',
                                    onPressed: _voicesLoading
                                        ? null
                                        : () =>
                                              _loadVoices(TtsEngineKind.system),
                                    icon: const Icon(Icons.refresh),
                                  ),
                                ],
                              ),
                            ],
                            if (engine == TtsEngineKind.azure) ...[
                              NativeTextField(
                                key: const ValueKey('tts-azure-region-field'),
                                controller: _azureRegionController,
                                decoration: const InputDecoration(
                                  labelText: 'Region（例如 eastasia）',
                                ),
                              ),
                              const SizedBox(height: 8),
                              NativeTextField(
                                key: const ValueKey('tts-azure-key-field'),
                                controller: _azureKeyController,
                                native: false,
                                obscureText: true,
                                decoration: InputDecoration(
                                  labelText: 'Speech Key',
                                  hintText: _hasAzureKey
                                      ? '已保存；留空表示不修改'
                                      : '粘贴 Azure Speech Key',
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  FilledButton(
                                    key: const ValueKey('tts-azure-save'),
                                    onPressed: _saveAzure,
                                    child: const Text('保存 Azure 设置'),
                                  ),
                                  const SizedBox(width: 8),
                                  if (_hasAzureKey)
                                    TextButton(
                                      key: const ValueKey('tts-azure-clear'),
                                      onPressed: _clearAzureKey,
                                      child: const Text('清除 Key'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  key: const ValueKey('tts-azure-test'),
                                  onPressed: _voicesLoading ? null : _testAzure,
                                  icon: _voicesLoading
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.wifi_tethering_outlined,
                                          size: 18,
                                        ),
                                  label: Text(
                                    _voicesLoading ? '测试中…' : '保存并测试连接',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _dropdown<String>(
                                      label: 'Azure 音色',
                                      value: settings.ttsAzureVoice,
                                      items: _voiceItems(
                                        settings.ttsAzureVoice,
                                        '自动（zh-CN-XiaoxiaoNeural）',
                                      ),
                                      onChanged: (value) {
                                        if (value == null) return;
                                        controller.mutate(
                                          (s) =>
                                              s.copyWith(ttsAzureVoice: value),
                                        );
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey(
                                      'tts-azure-voices-refresh',
                                    ),
                                    tooltip: '刷新 Azure 音色（需已保存 Key）',
                                    onPressed: _voicesLoading
                                        ? null
                                        : () =>
                                              _loadVoices(TtsEngineKind.azure),
                                    icon: const Icon(Icons.refresh),
                                  ),
                                ],
                              ),
                            ],
                            if (engine == TtsEngineKind.sherpa) ...[
                              _dropdown<int>(
                                label: 'Kokoro 音色（speaker id）',
                                value: settings.ttsSherpaSpeakerId.clamp(
                                  0,
                                  102,
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: 3,
                                    child: Text('zf_001 · 中文女声 (3)'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 58,
                                    child: Text('zm_009 · 中文男声 (58)'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 0,
                                    child: Text('af_maple · 英文女声 (0)'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 1,
                                    child: Text('af_sol · 英文女声 (1)'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 2,
                                    child: Text('bf_vale · 英文女声 (2)'),
                                  ),
                                  if (!const {
                                    0,
                                    1,
                                    2,
                                    3,
                                    58,
                                  }.contains(settings.ttsSherpaSpeakerId))
                                    DropdownMenuItem(
                                      value: settings.ttsSherpaSpeakerId.clamp(
                                        0,
                                        102,
                                      ),
                                      child: Text(
                                        '当前音色 (${settings.ttsSherpaSpeakerId.clamp(0, 102)})',
                                      ),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  controller.mutate(
                                    (s) =>
                                        s.copyWith(ttsSherpaSpeakerId: value),
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                              Text(
                                modelInstalled
                                    ? '模型已安装：Kokoro v1.1-zh int8（中文 + 英文）。'
                                    : '模型未安装。约 147MB 下载，解压后约 215MB，请预留约 400MB 空间。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: modelInstalled
                                      ? t.colors.success
                                      : t.colors.hint,
                                ),
                              ),
                              if (_modelBusy) ...[
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: _modelProgress > 0
                                      ? _modelProgress
                                      : null,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _modelProgress > 0 &&
                                          _modelProgress < 1 &&
                                          _modelMessage == null
                                      ? '下载中 ${(_modelProgress * 100).round()}%'
                                      : (_modelMessage ??
                                            (modelInstalled
                                                ? '处理中...'
                                                : '正在下载...')),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: t.colors.hint,
                                  ),
                                ),
                              ] else if (_modelMessage != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _modelMessage!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _modelError
                                        ? t.colors.danger
                                        : t.colors.hint,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              NativeTextField(
                                key: const ValueKey('tts-mirror-field'),
                                controller: _mirrorController,
                                decoration: const InputDecoration(
                                  labelText: '自定义镜像 URL（可选，必须是 https）',
                                  hintText: '留空：内置镜像优先，最后回退官方 GitHub',
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (_modelBusy && _downloadCancel != null)
                                    OutlinedButton.icon(
                                      key: const ValueKey('tts-sherpa-cancel'),
                                      onPressed: _cancelDownload,
                                      icon: const Icon(
                                        Icons.stop_circle_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('取消下载'),
                                    ),
                                  FilledButton.icon(
                                    key: const ValueKey('tts-sherpa-download'),
                                    onPressed: _modelBusy
                                        ? null
                                        : _downloadModel,
                                    icon: const Icon(
                                      Icons.download_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      modelInstalled
                                          ? '重新下载模型'
                                          : (_modelPartialBytes > 0
                                                ? '继续下载模型'
                                                : '下载模型'),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    key: const ValueKey('tts-sherpa-import'),
                                    onPressed: _modelBusy ? null : _importModel,
                                    icon: const Icon(
                                      Icons.file_open_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('导入模型包'),
                                  ),
                                  if (modelInstalled)
                                    TextButton(
                                      key: const ValueKey('tts-sherpa-delete'),
                                      onPressed: _modelBusy
                                          ? null
                                          : _deleteModel,
                                      child: const Text('删除模型'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '官方包：kokoro-int8-multi-lang-v1_1.tar.bz2；下载优先尝试内置镜像再回退官方 GitHub，自定义镜像与导入文件同样必须通过官方 SHA-256 校验。模型不会自动下载。',
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.6,
                                  color: t.colors.hint,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '试听与缓存',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: t.colors.text2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.icon(
                                  key: const ValueKey('tts-sample-button'),
                                  onPressed: _sampleBusy ? null : _sample,
                                  icon: _sampleBusy
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 18,
                                        ),
                                  label: const Text('试听当前引擎'),
                                ),
                                OutlinedButton.icon(
                                  key: const ValueKey('tts-clear-cache'),
                                  onPressed: _clearCache,
                                  icon: const Icon(
                                    Icons.cleaning_services_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('清除朗读缓存'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '试听会使用上方选中的引擎；系统语音/本地模型不会联网，云端引擎需先同意并联网。',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: t.colors.hint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
