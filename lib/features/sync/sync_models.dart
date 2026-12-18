import 'dart:convert';

/// 同步包格式常量：外层是明文头 + 密文载荷，头部只放「有多少数据、什么时候导出」这类
/// 不含内容的摘要，所以没口令也能在页面上显示对端概况。
const String syncFormat = 'paper_space.sync';
const int syncFormatVersion = 1;

/// 仅进度包使用更高信封版本，旧版 App 会明确提示升级，
/// 不会把缺少正文的包当内容包合并。
const int progressEnvelopeVersion = 2;
const String syncKdf = 'pbkdf2-hmac-sha256';
const String syncCipher = 'aes-gcm-256';

/// 同步范围：完整备份（默认）、只同步复习进度，或独立刷题数据。
const String syncScopeFull = 'full';
const String syncScopeProgress = 'progress';
const String syncScopePractice = 'practice';

/// 仅进度包格式（与完整备份包分开，避免被旧合并逻辑当作内容包吃下）。
const String progressFormat = 'paper_space.progress';
const int progressFormatVersion = 1;

/// 独立刷题同步包：只含刷题库、题目与每题统计，不含 FSRS 或 AI 会话。
/// 与完整备份/进度包分开，旧版 App 会因 scope 不认识而拒绝合并。
const String practiceFormat = 'paper_space.practice';

/// v3：只同步题目纯文本（不携带 images 等媒体），作答统计为可选进度；
/// 保留 v2 的增量基线（seq/base_seq）与对端确认。
const int practiceFormatVersion = 3;

/// 同步包的明文头（不含任何卡片/笔记正文）。
class SyncEnvelope {
  const SyncEnvelope({
    required this.deviceId,
    required this.deviceName,
    required this.exportedAt,
    required this.rowCounts,
    required this.schemaVersion,
    required this.iterations,
    required this.salt,
    required this.nonce,
    required this.mac,
    required this.payload,
    this.version = syncFormatVersion,
    this.scope = syncScopeFull,
    this.seen = const <String, int>{},
  });

  final int version;

  /// full / progress / practice；旧包没有该字段，按 full 处理。
  final String scope;
  final String deviceId;
  final String deviceName;
  final DateTime exportedAt;

  /// 表 → 行数（明文，仅用于摘要展示）。
  final Map<String, int> rowCounts;

  final int schemaVersion;
  final int iterations;
  final String salt;
  final String nonce;
  final String mac;
  final String payload;

  /// 本包作者已经合并过的对端包时间：对端设备 ID → 已合并的 exportedAt（毫秒）。
  /// 只用来推进增量同步的基线（对端确认收到我上一次推送）；旧包没有这个字段。
  final Map<String, int> seen;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'format': syncFormat,
    'version': version,
    'scope': scope,
    'device_id': deviceId,
    'device_name': deviceName,
    'exported_at': exportedAt.toUtc().millisecondsSinceEpoch,
    'schema_version': schemaVersion,
    'rows': rowCounts,
    'kdf': <String, dynamic>{
      'alg': syncKdf,
      'iterations': iterations,
      'salt': salt,
    },
    'cipher': <String, dynamic>{'alg': syncCipher, 'nonce': nonce, 'mac': mac},
    'payload': payload,
    if (seen.isNotEmpty) 'seen': seen,
  };

  /// 解析信封；格式不符 / 版本过新 / 字段缺失都抛 [SyncFormatException]。
  factory SyncEnvelope.parse(Map<String, dynamic> json) {
    if (json['format'] != syncFormat) {
      throw const SyncFormatException('不是纸间的同步包');
    }
    final version = _int(json['version'], 'version');
    if (version > progressEnvelopeVersion) {
      throw SyncFormatException(
        '同步包版本 $version 高于本机支持（$progressEnvelopeVersion），请先升级 App',
      );
    }
    final rawScope = json['scope'];
    final scope = rawScope ?? syncScopeFull;
    if (scope != syncScopeFull &&
        scope != syncScopeProgress &&
        scope != syncScopePractice) {
      throw const SyncFormatException('同步包范围不受支持，请先升级 App');
    }
    final kdf = json['kdf'];
    final cipher = json['cipher'];
    if (kdf is! Map || cipher is! Map) {
      throw const SyncFormatException('同步包缺少加密头');
    }
    if (kdf['alg'] != syncKdf || cipher['alg'] != syncCipher) {
      throw const SyncFormatException('同步包使用了不支持的加密算法');
    }
    final rows = <String, int>{};
    final rawRows = json['rows'];
    if (rawRows is Map) {
      for (final entry in rawRows.entries) {
        if (entry.value is int) rows['${entry.key}'] = entry.value as int;
      }
    }
    final rawSeen = json['seen'];
    final seen = <String, int>{};
    if (rawSeen is Map) {
      for (final entry in rawSeen.entries) {
        final value = entry.value;
        if (value is num) seen['${entry.key}'] = value.toInt();
      }
    }
    return SyncEnvelope(
      version: version,
      scope: scope as String,
      deviceId: _string(json['device_id'], 'device_id'),
      deviceName: _string(json['device_name'], 'device_name'),
      exportedAt: DateTime.fromMillisecondsSinceEpoch(
        _int(json['exported_at'], 'exported_at'),
        isUtc: true,
      ).toLocal(),
      rowCounts: rows,
      schemaVersion: _int(json['schema_version'], 'schema_version'),
      iterations: _int(kdf['iterations'], 'iterations'),
      salt: _string(kdf['salt'], 'salt'),
      nonce: _string(cipher['nonce'], 'nonce'),
      mac: _string(cipher['mac'], 'mac'),
      payload: _string(json['payload'], 'payload'),
      seen: seen,
    );
  }

  static int _int(Object? value, String field) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw SyncFormatException('同步包字段 $field 缺失或类型不对');
  }

  static String _string(Object? value, String field) {
    if (value is String && value.isNotEmpty) return value;
    throw SyncFormatException('同步包字段 $field 缺失');
  }
}

/// 同步包格式错误。
class SyncFormatException implements Exception {
  const SyncFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 口令错误或密文被改动（AES-GCM 认证失败）。
class SyncPassphraseException implements Exception {
  const SyncPassphraseException([this.message = '口令不对，或者文件被改过']);

  final String message;

  @override
  String toString() => message;
}

/// 信封 → JSON 文本。
String encodeSyncEnvelope(SyncEnvelope envelope) =>
    const JsonEncoder.withIndent('  ').convert(envelope.toJson());

/// JSON 文本 → 信封。
SyncEnvelope decodeSyncEnvelope(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const SyncFormatException('同步文件不是合法 JSON');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const SyncFormatException('同步文件不是 JSON 对象');
  }
  return SyncEnvelope.parse(decoded);
}
