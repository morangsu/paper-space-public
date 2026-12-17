import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'sync_models.dart';

/// 增量推送状态的存储键（app_settings，不新增 schema，导出备份时排除）。
const String syncPushStateKey = 'sync_push_state_v1';
const int syncPushStateVersion = 1;

/// 进度指纹：卡片按 `笔记uid|ord`、计数按 `日期|科目id` 记一份短哈希。
/// 任何一列变了指纹就变，所以「相对基线只发变了的行」不会漏数据。
class ProgressFingerprints {
  const ProgressFingerprints({
    required this.cards,
    required this.counters,
    required this.logsMaxAt,
  });

  final Map<String, String> cards;
  final Map<String, String> counters;
  final int logsMaxAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cards': cards,
        'counters': counters,
        'logs_max_at': logsMaxAt,
      };

  static ProgressFingerprints? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final cards = raw['cards'];
    final counters = raw['counters'];
    if (cards is! Map || counters is! Map) return null;
    return ProgressFingerprints(
      cards: _stringMap(cards),
      counters: _stringMap(counters),
      logsMaxAt: (raw['logs_max_at'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<String, String> _stringMap(Object? raw) {
    if (raw is! Map) return <String, String>{};
    return <String, String>{
      for (final entry in raw.entries)
        if (entry.value is String) '${entry.key}': entry.value as String,
    };
  }
}

/// 本机推送状态：
/// - baseline：所有已知对端都已确认收到的那个时间点的指纹（低水位线）；
/// - pending：最近一次推送时的指纹，等对端确认后晋升为 baseline；
/// - peerSeen：对端设备 → 已合并过的对端包 exportedAt（写进信封 `seen` 供对端推进基线）。
class SyncPushState {
  const SyncPushState({
    this.baselineAt,
    this.baseline,
    this.pendingAt,
    this.pending,
    this.peerSeen = const {},
    this.peerAck = const {},
  });

  static const empty = SyncPushState();

  final DateTime? baselineAt;
  final ProgressFingerprints? baseline;
  /// 最近一次推送的 exportedAt（毫秒）。对端确认 >= 它，就把 pending 晋升为 baseline。
  final int? pendingAt;
  final ProgressFingerprints? pending;
  final Map<String, int> peerSeen;

  /// 对端设备 → 对端包里记录「它已合并过的本机包 exportedAt（毫秒）」。
  final Map<String, int> peerAck;

  bool get hasBaseline => baselineAt != null && baseline != null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': syncPushStateVersion,
        if (baselineAt != null) 'baseline_at': baselineAt!.toUtc().toIso8601String(),
        if (baseline != null) 'baseline': baseline!.toJson(),
        if (pendingAt != null) 'pending_at': pendingAt,
        if (pending != null) 'pending': pending!.toJson(),
        'peer_seen': peerSeen,
        'peer_ack': peerAck,
      };

  String encode() => jsonEncode(toJson());

  static SyncPushState tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const SyncPushState();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const SyncPushState();
      if (decoded['version'] != syncPushStateVersion) return const SyncPushState();
      final peerSeenRaw = decoded['peer_seen'];
      final peerAckRaw = decoded['peer_ack'];
      return SyncPushState(
        baselineAt: DateTime.tryParse(decoded['baseline_at'] as String? ?? '')?.toUtc(),
        baseline: ProgressFingerprints.tryParse(decoded['baseline']),
        pendingAt: (decoded['pending_at'] as num?)?.toInt(),
        pending: ProgressFingerprints.tryParse(decoded['pending']),
        peerSeen: <String, int>{
          if (peerSeenRaw is Map)
            for (final entry in peerSeenRaw.entries)
              if (entry.value is num) '${entry.key}': (entry.value as num).toInt(),
        },
        peerAck: <String, int>{
          if (peerAckRaw is Map)
            for (final entry in peerAckRaw.entries)
              if (entry.value is num) '${entry.key}': (entry.value as num).toInt(),
        },
      );
    } on FormatException {
      return const SyncPushState();
    } on TypeError {
      return const SyncPushState();
    }
  }

  SyncPushState copyWith({
    DateTime? baselineAt,
    ProgressFingerprints? baseline,
    bool clearBaseline = false,
    int? pendingAt,
    ProgressFingerprints? pending,
    bool clearPending = false,
    Map<String, int>? peerSeen,
    Map<String, int>? peerAck,
  }) => SyncPushState(
        baselineAt: clearBaseline ? null : (baselineAt ?? this.baselineAt),
        baseline: clearBaseline ? null : (baseline ?? this.baseline),
        pendingAt: clearPending ? null : (pendingAt ?? this.pendingAt),
        pending: clearPending ? null : (pending ?? this.pending),
        peerSeen: peerSeen ?? this.peerSeen,
        peerAck: peerAck ?? this.peerAck,
      );

  /// 所有当前在场对端都确认合并过 [pendingAt] 时，把 pending 晋升为基线。
  SyncPushState promotedIfAcked(int ackedAt) {
    final pendingAtValue = pendingAt;
    final pendingValue = pending;
    if (pendingAtValue == null || pendingValue == null) return this;
    if (ackedAt < pendingAtValue) return this;
    return copyWith(
      baselineAt: DateTime.fromMillisecondsSinceEpoch(pendingAtValue, isUtc: true),
      baseline: pendingValue,
    );
  }

  /// 记下合并过的对端包时间（只前进不后退）。
  SyncPushState withPeerSeen(Map<String, int> merged) {
    final next = Map<String, int>.from(peerSeen);
    merged.forEach((id, at) {
      final old = next[id];
      if (old == null || at > old) next[id] = at;
    });
    return copyWith(peerSeen: next);
  }

  /// 记下对端确认已合并的本机包时间（只前进不后退）。
  SyncPushState withPeerAcks(Map<String, int> acks) {
    final next = Map<String, int>.from(peerAck);
    acks.forEach((id, at) {
      final old = next[id];
      if (old == null || at > old) next[id] = at;
    });
    return copyWith(peerAck: next);
  }

  /// 所有已知对端是否都确认收到了 [pendingAt] 那一份。没有已知对端返回 false，
  /// 避免第一台设备自己跟自己「确认」。
  bool allPeersAckedPending() {
    final pendingAtValue = pendingAt;
    if (pendingAtValue == null) return false;
    final known = peerSeen.keys;
    if (known.isEmpty) return false;
    for (final peer in known) {
      if ((peerAck[peer] ?? 0) < pendingAtValue) return false;
    }
    return true;
  }

  /// 所有已知对端当前都已确认的基线时间足够新：可以把 baseline 作为增量基准。
  bool baseUsableByAllPeers() {
    final baselineAtValue = baselineAt;
    if (baselineAtValue == null || baseline == null) return false;
    final known = peerSeen.keys;
    if (known.isEmpty) return false;
    final baselineMs = baselineAtValue.millisecondsSinceEpoch;
    for (final peer in known) {
      if ((peerAck[peer] ?? 0) < baselineMs) return false;
    }
    return true;
  }
}

/// 从一份「完整进度包」算指纹。
ProgressFingerprints fingerprintsOfProgressPackage(Map<String, dynamic> full) {
  final noteKeys = <int, String>{};
  for (final note in _rows(full, 'notes')) {
    final id = _int(note, 'id');
    if (id == null) continue;
    noteKeys[id] = _noteKey(note);
  }
  final cards = <String, String>{};
  for (final card in _rows(full, 'cards')) {
    final noteId = _int(card, 'note_id');
    if (noteId == null) continue;
    final ord = _int(card, 'ord') ?? 0;
    cards['${noteKeys[noteId] ?? '#$noteId'}|$ord'] = _cardFingerprint(card);
  }
  final counters = <String, String>{};
  for (final counter in _rows(full, 'daily_counters')) {
    final date = _str(counter, 'date_local');
    final deckId = _int(counter, 'deck_id');
    if (date == null || deckId == null) continue;
    counters['$date|$deckId'] = _counterFingerprint(counter);
  }
  var logsMaxAt = 0;
  for (final log in _rows(full, 'review_logs')) {
    final reviewedAt = _int(log, 'reviewed_at') ?? 0;
    if (reviewedAt > logsMaxAt) logsMaxAt = reviewedAt;
  }
  return ProgressFingerprints(cards: cards, counters: counters, logsMaxAt: logsMaxAt);
}

/// 把完整进度包裁成「相对基线」的增量包：只带变了的卡片（含其笔记映射）、
/// 自基线以来（含同一毫秒）的日志、变了的计数。
///
/// 科目表很小且合并要靠它对齐 id，始终全带；增量日志引用的卡片也带上，
/// 这样对端合并日志时还能认出卡片。
Map<String, dynamic> diffProgressPackage(
  Map<String, dynamic> full,
  ProgressFingerprints baseline, {
  required DateTime now,
  required int baseAtMs,
}) {
  final current = fingerprintsOfProgressPackage(full);
  final noteKeys = <int, String>{};
  final noteRows = <int, Map<String, dynamic>>{};
  for (final note in _rows(full, 'notes')) {
    final id = _int(note, 'id');
    if (id == null) continue;
    noteRows[id] = note;
    noteKeys[id] = _noteKey(note);
  }
  final changedNoteIds = <int>{};
  final changedCards = <Map<String, dynamic>>[];
  final cardIdByKey = <String, int>{};
  for (final card in _rows(full, 'cards')) {
    final noteId = _int(card, 'note_id');
    if (noteId == null) continue;
    final ord = _int(card, 'ord') ?? 0;
    final key = '${noteKeys[noteId] ?? '#$noteId'}|$ord';
    final id = _int(card, 'id');
    if (id != null) cardIdByKey[key] = id;
    if (baseline.cards[key] == _cardFingerprint(card)) continue;
    changedCards.add(card);
    changedNoteIds.add(noteId);
  }
  final changedCounters = <Map<String, dynamic>>[];
  for (final counter in _rows(full, 'daily_counters')) {
    final date = _str(counter, 'date_local');
    final deckId = _int(counter, 'deck_id');
    if (date == null || deckId == null) continue;
    final key = '$date|$deckId';
    if (baseline.counters[key] == current.counters[key]) continue;
    changedCounters.add(counter);
  }
  final changedLogs = <Map<String, dynamic>>[];
  final changedCardIds = <int>{
    for (final card in changedCards)
      if (_int(card, 'id') != null) _int(card, 'id')!,
  };
  final logCards = <int>{};
  for (final log in _rows(full, 'review_logs')) {
    final reviewedAt = _int(log, 'reviewed_at') ?? 0;
    // 与基线同一毫秒的日志也带上：宁可重复（对端按 key 去重）也不能漏。
    if (reviewedAt < baseline.logsMaxAt) continue;
    changedLogs.add(log);
    final cardId = _int(log, 'card_id');
    if (cardId != null) logCards.add(cardId);
  }
  // 日志引用但进度没变的卡片：只带 id 映射（值不变，合并时对端不会改任何列）。
  for (final card in _rows(full, 'cards')) {
    final id = _int(card, 'id');
    if (id == null || !logCards.contains(id)) continue;
    if (changedCardIds.add(id)) {
      changedCards.add(card);
      final noteId = _int(card, 'note_id');
      if (noteId != null) changedNoteIds.add(noteId);
    }
  }
  return <String, dynamic>{
    ...full,
    'format': progressFormat,
    'format_version': progressFormatVersion,
    'exported_at': now.toUtc().toIso8601String(),
    'incremental': true,
    'base_at': baseAtMs,
    'decks': _rows(full, 'decks'),
    'notes': [
      for (final id in changedNoteIds)
        if (noteRows[id] != null) noteRows[id]!,
    ],
    'cards': changedCards,
    'review_logs': changedLogs,
    'daily_counters': changedCounters,
  };
}

String _noteKey(Map<String, dynamic> note) {
  final uid = _str(note, 'uid');
  if (uid != null && uid.isNotEmpty) return uid;
  return '#${_int(note, 'id')}';
}

String _cardFingerprint(Map<String, dynamic> card) => _fingerprint(<Object?>[
      _int(card, 'state'),
      _int(card, 'step_idx'),
      _num(card, 'stability'),
      _num(card, 'difficulty'),
      _str(card, 'fsrs_version'),
      _int(card, 'due'),
      _int(card, 'last_review'),
      _int(card, 'reps'),
      _int(card, 'lapses'),
      _int(card, 'suspended'),
      _int(card, 'buried_until'),
      _int(card, 'leech'),
      _int(card, 'starred'),
    ]);

String _counterFingerprint(Map<String, dynamic> counter) => _fingerprint(<Object?>[
      _int(counter, 'new_count'),
      _int(counter, 'review_count'),
    ]);

String _fingerprint(List<Object?> parts) {
  final digest = sha256.convert(utf8.encode(jsonEncode(parts))).toString();
  return digest.substring(0, 16);
}

List<Map<String, dynamic>> _rows(Map<String, dynamic> json, String table) {
  final raw = json[table];
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map<String, dynamic>) row,
  ];
}

int? _int(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

num? _num(Map<String, dynamic> row, String key) {
  final value = row[key];
  return value is num ? value : null;
}

String? _str(Map<String, dynamic> row, String key) {
  final value = row[key];
  return value is String ? value : null;
}
