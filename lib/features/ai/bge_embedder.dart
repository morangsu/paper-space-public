import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// 本地文本向量化（ADR-001 决策 B 的 B 项）。
///
/// 模型：bge-small-zh-v1.5 的社区 **int8** 预量化版（MIT 许可，23.9MB）。
/// 选 int8 是 ADR 里钉死的决定：不做自行量化，直接用社区预量化产物。
///
/// 池化用 **mean pooling + L2 归一**：bge 系列的句向量是这么定义的；
/// 用 CLS 池化也能跑，但语义召回明显更差。
class BgeEmbedder {
  BgeEmbedder._(this._session, this._tokenizer);

  /// 模型在 assets 里的路径（见 pubspec）。
  static const modelAsset = 'assets/models/bge-small-zh-int8.onnx';
  static const tokenizerAsset = 'assets/models/bge-tokenizer.json';

  /// 输出维度：bge-small 是 512。
  static const dimension = 512;

  final OrtSession _session;
  final _WordPieceTokenizer _tokenizer;

  static Future<BgeEmbedder>? _instance;

  /// 进程内单例：模型加载约 650ms（真机），不能每次召回都重来。
  ///
  /// 缓存的是 **Future 而不是结果**：补齐任务在后台跑、用户同时提问时，
  /// 两个调用会同时进到这里。若只缓存结果，两边都会走到 createSessionFromAsset，
  /// 建出两个 ONNX session（模型 23MB，白占一倍内存）。
  /// 缓存 Future 则后到者直接 await 同一次加载。
  static Future<BgeEmbedder> instance() {
    final cached = _instance;
    if (cached != null) return cached;
    final future = _load();
    _instance = future;
    // 加载失败不能永久缓存失败：否则一次偶发失败（原生库暂不可用）
    // 会让之后所有召回与补齐都永久走不到模型。
    // 这里用 then 而不返回派生 Future：只做清理，原 Future 的错误仍交给调用方。
    future.then<void>(
      (_) {},
      onError: (Object e) {
        if (identical(_instance, future)) _instance = null;
      },
    );
    return future;
  }

  static Future<BgeEmbedder> _load() async {
    final ort = OnnxRuntime();
    final session = await ort.createSessionFromAsset(modelAsset);
    final raw = await rootBundle.loadString(tokenizerAsset);
    final tokenizer = _WordPieceTokenizer(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    return BgeEmbedder._(session, tokenizer);
  }

  /// 单条文本 → 512 维单位向量。
  ///
  /// 实测（桌面 CPU，int8）：6 字 0.9ms、30 字 2.8ms；
  /// 手机上的真实耗时要另行量测，所以调用方**不要**假设它便宜到可以批量循环。
  Future<Float32List> embed(String text) async {
    final encoded = _tokenizer.encode(text);
    final ids = encoded.ids;
    final mask = encoded.attentionMask;
    final len = ids.length;

    // 必须是 Int64List：OrtValue.fromList 对普通 List<int> 会判成 int32，
    // 而 bge 的 ONNX 图声明的输入是 int64，运行时直接报 ORT_INVALID_ARGUMENT。
    // 桌面 Python 基准里 tokenizers 直接吐 int64，所以这条弯路只在 Dart 侧暴露。
    final inputs = {
      'input_ids': await OrtValue.fromList(Int64List.fromList(ids), [1, len]),
      'attention_mask': await OrtValue.fromList(Int64List.fromList(mask), [
        1,
        len,
      ]),
      'token_type_ids': await OrtValue.fromList(Int64List(len), [1, len]),
    };
    final outputs = await _session.run(inputs);
    final first = outputs.values.first;
    final data = await first.asList();

    // last_hidden_state: [1, len, 512] → 展平后按 token 做掩码均值。
    final flat = _flatten(data);
    final hidden = dimension;
    final pooled = Float64List(hidden);
    var counted = 0;
    for (var t = 0; t < len; t++) {
      if (mask[t] == 0) continue;
      counted++;
      final base = t * hidden;
      for (var d = 0; d < hidden; d++) {
        pooled[d] += flat[base + d];
      }
    }
    if (counted > 0) {
      for (var d = 0; d < hidden; d++) {
        pooled[d] /= counted;
      }
    }
    return l2Normalize(pooled);
  }

  /// 批量向量化（顺序执行；不建议一次塞太多条）。
  Future<List<Float32List>> embedAll(List<String> texts) async {
    final out = <Float32List>[];
    for (final text in texts) {
      out.add(await embed(text));
    }
    return out;
  }
}

/// L2 归一化成单位向量，这样余弦相似度就是点积。
Float32List l2Normalize(Float64List v) {
  var sum = 0.0;
  for (final x in v) {
    sum += x * x;
  }
  final norm = math.sqrt(sum);
  final out = Float32List(v.length);
  if (norm <= 0) return out;
  for (var i = 0; i < v.length; i++) {
    out[i] = v[i] / norm;
  }
  return out;
}

/// 余弦相似度（两个向量都已归一化时就是点积）。
double cosine(Float32List a, Float32List b) {
  var sum = 0.0;
  final n = math.min(a.length, b.length);
  for (var i = 0; i < n; i++) {
    sum += a[i] * b[i];
  }
  return sum;
}

List<double> _flatten(Object? data) {
  final out = <double>[];
  void walk(Object? node) {
    if (node is num) {
      out.add(node.toDouble());
    } else if (node is List) {
      for (final item in node) {
        walk(item);
      }
    }
  }

  walk(data);
  return out;
}

/// 一个 token 的编码结果。
///
/// 只保留 id：推理只需要 input_ids / attention_mask。
/// 曾经在这里额外维护 token 字符串，靠遍历 21128 条词表反查，
/// 30 字的文本要多做 60 多万次比较，纯属浪费。
class EncodedText {
  const EncodedText(this.ids);

  final List<int> ids;

  List<int> get attentionMask => List<int>.filled(ids.length, 1);
}

/// 最小可用的 WordPiece 编码器，只做 bge 需要的部分。
///
/// 为什么不引 tokenizers 包：那条路要额外的 native 依赖与构建产物，
/// 而 bge 用的就是标准 BERT 词表 + 贪心最长匹配，自己实现 60 行足够。
class _WordPieceTokenizer {
  _WordPieceTokenizer(Map<String, dynamic> json) {
    final model = json['model'] as Map<String, dynamic>;
    final vocab = model['vocab'] as Map<String, dynamic>;
    vocab.forEach((token, id) => _vocab[token] = (id as num).toInt());
    _unk = _vocab['[UNK]'] ?? 100;
    _cls = _vocab['[CLS]'] ?? 101;
    _sep = _vocab['[SEP]'] ?? 102;
    _maxLen = 512;
  }

  final _vocab = <String, int>{};
  late final int _unk;
  late final int _cls;
  late final int _sep;
  late final int _maxLen;

  EncodedText encode(String text) {
    final ids = <int>[_cls];
    // 按标点与空白切分；中文逐字切（bge 的中文词表就是单字粒度）。
    for (final piece in _split(text)) {
      for (final id in _wordPiece(piece)) {
        if (ids.length >= _maxLen - 1) break;
        ids.add(id);
      }
    }
    ids.add(_sep);
    // ids 恒为 [_CLS, ..., _SEP]，长度 ≥2，不需要补位分支。
    return EncodedText(ids);
  }

  Iterable<String> _split(String text) sync* {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (_isCjk(rune) || _isPunct(ch) || ch.trim().isEmpty) {
        final pending = buffer.toString();
        if (pending.isNotEmpty) {
          yield pending;
          buffer.clear();
        }
        if (ch.trim().isNotEmpty) yield ch;
      } else {
        buffer.write(ch);
      }
    }
    final tail = buffer.toString();
    if (tail.isNotEmpty) yield tail;
  }

  bool _isCjk(int rune) =>
      (rune >= 0x4E00 && rune <= 0x9FFF) ||
      (rune >= 0x3040 && rune <= 0x30FF) ||
      (rune >= 0xAC00 && rune <= 0xD7AF);

  bool _isPunct(String ch) =>
      RegExp(r'[!-/:-@\[\]-\`{-~。，、；：？！（）《》「」『』]').hasMatch(ch);

  Iterable<int> _wordPiece(String word) sync* {
    final lower = word.toLowerCase();
    if (lower.isEmpty) return;
    final direct = _vocab[lower];
    if (direct != null) {
      yield direct;
      return;
    }
    var start = 0;
    final pieces = <int>[];
    while (start < lower.length) {
      var end = lower.length;
      var found = -1;
      while (start < end) {
        var piece = lower.substring(start, end);
        if (start > 0) piece = '##$piece';
        final id = _vocab[piece];
        if (id != null) {
          found = id;
          break;
        }
        end--;
      }
      if (found < 0) {
        yield _unk;
        return;
      }
      pieces.add(found);
      start = end;
    }
    yield* pieces;
  }
}
