import '../cards/cloze.dart';
import '../cards/dedupe.dart';

/// 导入流程的中间模型（§6.3：选文件 → 后台解析 → 规范化 → 映射 → 去重 → 预览 → 确认写入 → 报告）。

enum ImportSkipReason {
  multiField('多字段'),
  cloze('填空卡'),
  media('含图片/音频'),
  duplicate('重复'),
  invalid('内容为空或格式错误'),
  unsupportedType('不支持的卡片类型');

  const ImportSkipReason(this.label);

  final String label;
}

class ImportRow {
  const ImportRow({
    required this.index,
    required this.front,
    required this.back,
    this.clozeText = '',
  });

  final int index;
  final String front;
  final String back;

  /// 填空卡的原始文本（含 {{cN::...}}）；正反面卡为空。
  final String clozeText;

  bool get isCloze => clozeText.isNotEmpty;

  String get dedupeKeySource =>
      isCloze ? clozeDedupeKey(clozeText) : dedupeKey(front: front, back: back);

  /// 该行会派生的卡片数量（填空卡按唯一 cN 数）。
  int get derivedCardCount {
    if (!isCloze) return 1;
    try {
      return ClozeTemplate.parse(clozeText).ords.length;
    } on ClozeParseException {
      return 1;
    }
  }
}

class ImportSkip {
  const ImportSkip({required this.index, required this.reason, this.detail = ''});

  final int index;
  final ImportSkipReason reason;
  final String detail;

  String get label => detail.isEmpty ? reason.label : '${reason.label}：$detail';
}

class ImportPreview {
  const ImportPreview({
    required this.fileName,
    required this.format,
    required this.total,
    required this.accepted,
    required this.skipped,
    required this.warnings,
  });

  final String fileName;
  final String format;
  final int total;
  final List<ImportRow> accepted;
  final List<ImportSkip> skipped;
  final List<String> warnings;

  ImportPreview copyWith({
    List<ImportRow>? accepted,
    List<ImportSkip>? skipped,
    List<String>? warnings,
  }) => ImportPreview(
    fileName: fileName,
    format: format,
    total: total,
    accepted: accepted ?? this.accepted,
    skipped: skipped ?? this.skipped,
    warnings: warnings ?? this.warnings,
  );
}

class ImportReport {
  const ImportReport({
    required this.inserted,
    required this.skipped,
    required this.failed,
    required this.details,
  });

  final int inserted;
  final int skipped;
  final int failed;
  final List<String> details;
}

/// 解析产物（可在 isolate 之间传递）。
class ParsedImport {
  const ParsedImport({
    required this.format,
    required this.total,
    required this.accepted,
    required this.skipped,
    required this.warnings,
  });

  final String format;
  final int total;
  final List<ImportRow> accepted;
  final List<ImportSkip> skipped;
  final List<String> warnings;
}
