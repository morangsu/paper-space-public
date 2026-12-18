import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

/// 本机刷题同步状态键（practice_meta，不随包/备份走）。
/// 故意不以 `practice_sync_` 开头：设置仓储按该前缀批量读键，
/// 状态 JSON 很大，不应在每次读设置时一起拉出来。
const String practiceSyncStateKey = 'practice_local_state_v1';
const int practiceSyncStateVersion = 1;

/// 每台设备自己的刷题同步序号状态。
///
/// 协议（两台/多台设备都适用，不依赖跨设备时钟）：
/// - `localSeq`：本机下一次推送使用的序号，单调递增；每次推送用新序号。
/// - `baselineSeq` + `baseline`：已被所有已知对端确认（ack）的增量基线（行指纹）。
/// - `pendingSeq` + `pending`：最近一次推送的行指纹；对端都确认后它同时成为新的 baseline。
/// - `peerHistory`：对端设备 → 已完整合并过的对端包序号集合，用来验证增量包的 base_seq。
/// - `peerAck`：对端设备 → 它已合并的本机包序号；来自对端信封的 `seen`。
/// 序号是包的身份，不是时间：设备时钟回拨/同毫秒不会混淆。
class PracticeSyncState {
  const PracticeSyncState({
    this.localSeq = 0,
    this.baselineSeq,
    this.baseline,
    this.pendingSeq,
    this.pending,
    this.peerHistory = const {},
    this.peerAck = const {},
    this.lastPushSeen = const {},
  });

  static const empty = PracticeSyncState();

  final int localSeq;
  final int? baselineSeq;
  final Map<String, String>? baseline;
  final int? pendingSeq;
  final Map<String, String>? pending;
  final Map<String, List<int>> peerHistory;
  final Map<String, int> peerAck;

  /// 最近一次成功写入的包所携带的 `seen`（对端包序号摘要）。
  ///
  /// 用来判断「数据没变、也没有新的对端确认要回传」时是否可以跳过重复写包，
  /// 避免每次启动自动同步都产生一个无意义的新包/新提交。
  final Map<String, int> lastPushSeen;

  bool get hasBaseline => baselineSeq != null && baseline != null;

  Set<String> get knownPeers => peerHistory.keys.toSet();

  /// 写进信封 `seen` 的摘要：每个对端最新一个已完整合并的包序号。
  Map<String, int> get seenByPeer => {
    for (final entry in peerHistory.entries)
      if (entry.value.isNotEmpty) entry.key: entry.value.reduce(math.max),
  };

  bool knowsPeerPackage(String peerId, int baseSeq) =>
      peerHistory[peerId]?.contains(baseSeq) ?? false;

  /// 所有已知对端都确认过 baseline 包时，才能把 baseline 当作增量基准。
  bool get baseUsableByAllPeers {
    final base = baselineSeq;
    if (base == null || baseline == null) return false;
    final peers = peerHistory.keys;
    if (peers.isEmpty) return false;
    for (final peer in peers) {
      if ((peerAck[peer] ?? 0) < base) return false;
    }
    return true;
  }

  bool get allPeersAckedPending {
    final pendingAt = pendingSeq;
    if (pendingAt == null) return false;
    final peers = peerHistory.keys;
    if (peers.isEmpty) return false;
    for (final peer in peers) {
      if ((peerAck[peer] ?? 0) < pendingAt) return false;
    }
    return true;
  }

  /// 所有已知对端都确认了最近一次推送，则把 pending 晋升为 baseline。
  PracticeSyncState promoteIfAcked() {
    if (!allPeersAckedPending || pending == null) return this;
    // 不清理 pending：它仍是「最近一次推送的指纹」，用于判断数据有没有再变。
    return copyWith(baselineSeq: pendingSeq, baseline: pending);
  }

  PracticeSyncState withOwnPush(
    int seq,
    Map<String, String> fingerprints,
    Map<String, int> seen,
  ) => copyWith(
    localSeq: seq,
    pendingSeq: seq,
    pending: fingerprints,
    lastPushSeen: seen,
  );

  /// 记录一个已完整合并的对端包序号；重复 seq 不重复计数。
  PracticeSyncState withMergedPeerPackage(String peerId, int seq) {
    final old = peerHistory[peerId] ?? const <int>[];
    if (old.contains(seq)) return this;
    final next = <int>[...old, seq]..sort();
    return copyWith(
      peerHistory: {...peerHistory, peerId: List.unmodifiable(next)},
    );
  }

  /// 对端在它的 `seen[ownId]` 里报告已合并的本机包序号。
  PracticeSyncState withPeerAck(String peerId, int? ownSeq) {
    if (ownSeq == null || ownSeq <= 0) return this;
    if ((peerAck[peerId] ?? 0) >= ownSeq) return this;
    return copyWith(peerAck: {...peerAck, peerId: ownSeq});
  }

  PracticeSyncState copyWith({
    int? localSeq,
    int? baselineSeq,
    Map<String, String>? baseline,
    int? pendingSeq,
    Map<String, String>? pending,
    bool clearBaseline = false,
    bool clearPending = false,
    Map<String, List<int>>? peerHistory,
    Map<String, int>? peerAck,
    Map<String, int>? lastPushSeen,
  }) => PracticeSyncState(
    localSeq: localSeq ?? this.localSeq,
    baselineSeq: clearBaseline ? null : (baselineSeq ?? this.baselineSeq),
    baseline: clearBaseline ? null : (baseline ?? this.baseline),
    pendingSeq: clearPending ? null : (pendingSeq ?? this.pendingSeq),
    pending: clearPending ? null : (pending ?? this.pending),
    peerHistory: peerHistory ?? this.peerHistory,
    peerAck: peerAck ?? this.peerAck,
    lastPushSeen: lastPushSeen ?? this.lastPushSeen,
  );

  Map<String, dynamic> toJson() => {
    'version': practiceSyncStateVersion,
    'local_seq': localSeq,
    if (baselineSeq != null) 'baseline_seq': baselineSeq,
    if (baseline != null) 'baseline': baseline,
    if (pendingSeq != null) 'pending_seq': pendingSeq,
    if (pending != null) 'pending': pending,
    'peer_history': peerHistory,
    'peer_ack': peerAck,
    'last_push_seen': lastPushSeen,
  };

  String encode() => jsonEncode(toJson());

  static PracticeSyncState tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return empty;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return empty;
      if (decoded['version'] != practiceSyncStateVersion) return empty;
      final historyRaw = decoded['peer_history'];
      final ackRaw = decoded['peer_ack'];
      final pushSeenRaw = decoded['last_push_seen'];
      final history = <String, List<int>>{};
      if (historyRaw is Map) {
        for (final entry in historyRaw.entries) {
          if (entry.value is! List) continue;
          history['${entry.key}'] = [
            for (final value in entry.value as List)
              if (value is num) value.toInt(),
          ]..sort();
        }
      }
      final ack = <String, int>{};
      if (ackRaw is Map) {
        for (final entry in ackRaw.entries) {
          if (entry.value is num) {
            ack['${entry.key}'] = (entry.value as num).toInt();
          }
        }
      }
      final pushSeen = <String, int>{};
      if (pushSeenRaw is Map) {
        for (final entry in pushSeenRaw.entries) {
          if (entry.value is num) {
            pushSeen['${entry.key}'] = (entry.value as num).toInt();
          }
        }
      }
      return PracticeSyncState(
        localSeq: (decoded['local_seq'] as num?)?.toInt() ?? 0,
        baselineSeq: (decoded['baseline_seq'] as num?)?.toInt(),
        baseline: _stringMap(decoded['baseline']),
        pendingSeq: (decoded['pending_seq'] as num?)?.toInt(),
        pending: _stringMap(decoded['pending']),
        peerHistory: history,
        peerAck: ack,
        lastPushSeen: pushSeen,
      );
    } on FormatException {
      return empty;
    } on TypeError {
      return empty;
    }
  }

  static Map<String, String>? _stringMap(Object? raw) {
    if (raw is! Map) return null;
    return {
      for (final entry in raw.entries)
        if (entry.value is String) '${entry.key}': entry.value as String,
    };
  }
}

/// 整份刷题同步包的行指纹（题库/题目/统计分别带前缀）。
Map<String, String> practiceFingerprintsOfPackage(
  Map<String, dynamic> package,
) {
  final result = <String, String>{};
  for (final row in _rows(package['banks'])) {
    final id = _str(row['id']);
    if (id == null || id.isEmpty) continue;
    result['b:$id'] = _bankFingerprint(row);
  }
  for (final row in _rows(package['questions'])) {
    final bankId = _str(row['bank_id']);
    final id = _str(row['id']);
    if (bankId == null || id == null) continue;
    result['q:$bankId\u0000$id'] = _questionFingerprint(row);
  }
  for (final row in _rows(package['stats'])) {
    final bankId = _str(row['bank_id']);
    final questionId = _str(row['question_id']);
    if (bankId == null || questionId == null) continue;
    result['s:$bankId\u0000$questionId'] = _statFingerprint(row);
  }
  return result;
}

/// 把完整包裁成相对 [baseline] 的增量包。只带指纹变了的行；
/// 删除/墓碑行仍在完整包里（本库不物理删行），所以也不会漏删。
Map<String, dynamic> diffPracticePackage(
  Map<String, dynamic> full,
  Map<String, String> baseline, {
  required int baseSeq,
}) {
  final changedBanks = <Map<String, dynamic>>[];
  for (final row in _rows(full['banks'])) {
    final id = _str(row['id']);
    if (id == null || baseline['b:$id'] == _bankFingerprint(row)) continue;
    changedBanks.add(row);
  }
  final changedQuestions = <Map<String, dynamic>>[];
  for (final row in _rows(full['questions'])) {
    final bankId = _str(row['bank_id']);
    final id = _str(row['id']);
    if (bankId == null || id == null) continue;
    final key = 'q:$bankId\u0000$id';
    if (baseline[key] == _questionFingerprint(row)) continue;
    changedQuestions.add(row);
  }
  final changedStats = <Map<String, dynamic>>[];
  for (final row in _rows(full['stats'])) {
    final bankId = _str(row['bank_id']);
    final questionId = _str(row['question_id']);
    if (bankId == null || questionId == null) continue;
    final key = 's:$bankId\u0000$questionId';
    if (baseline[key] == _statFingerprint(row)) continue;
    changedStats.add(row);
  }
  return <String, dynamic>{
    ...full,
    'incremental': true,
    'base_seq': baseSeq,
    'banks': changedBanks,
    'questions': changedQuestions,
    'stats': changedStats,
  };
}

String _bankFingerprint(Map<String, dynamic> row) => _fingerprint([
  row['id'],
  row['title'],
  row['source'],
  row['ord'],
  row['created_at'],
  row['updated_at'],
  row['deleted_at'],
]);

String _questionFingerprint(Map<String, dynamic> row) => _fingerprint([
  row['bank_id'],
  row['id'],
  row['ord'],
  row['payload'],
  row['updated_at'],
  row['deleted_at'],
]);

String _statFingerprint(Map<String, dynamic> row) => _fingerprint([
  row['bank_id'],
  row['question_id'],
  row['payload'],
  row['updated_at'],
  row['deleted_at'],
]);

String _fingerprint(List<Object?> parts) {
  final digest = sha256.convert(utf8.encode(jsonEncode(parts))).toString();
  return digest.substring(0, 16);
}

List<Map<String, dynamic>> _rows(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map) Map<String, dynamic>.from(row),
  ];
}

String? _str(Object? value) => value is String ? value : null;
