/// OCR 识别结果（v3.4 契约 §2.16）。
///
/// 与 RustO 的 [TextResult] 分开：领域层不该依赖某个引擎的类型，
/// 换引擎（或做兜底）时页面代码不用动。
class OcrBlock {
  const OcrBlock({
    required this.text,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;

  /// 0..1；低于 [lowConfidenceThreshold] 的块在界面上标黄并写「可能不准」。
  final double confidence;

  /// 原图像素坐标（轴对齐包围盒）。v3.4 不做框选交互，只用来排序。
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// 契约 §2.16「低置信度：黄底 + 可能不准」的判定线。
  ///
  /// 0.80 不是拍脑袋：PP-OCR 系列 score 是逐字符概率的均值，
  /// 印刷体正常在 0.9 以上，糊/斜/反光的行普遍掉到 0.8 以下。
  static const lowConfidenceThreshold = 0.80;

  bool get lowConfidence => confidence < lowConfidenceThreshold;

  double get centerY => (top + bottom) / 2;

  OcrBlock copyWith({String? text}) => OcrBlock(
    text: text ?? this.text,
    confidence: confidence,
    left: left,
    top: top,
    right: right,
    bottom: bottom,
  );
}

/// 一次识别的结局（契约 §2.16 要画的四个状态）。
enum OcrOutcome {
  /// 至少一行可信。
  success('识别成功'),

  /// 有文字但全部低置信度——能用，但要提醒核对。
  partial('部分成功'),

  /// 引擎报错（模型没装好、内存不足、图片读不了）。
  failed('识别失败'),

  /// 图里没有文字（黑屏、纯色、模糊到检测不到框）。
  noText('没有发现文字');

  const OcrOutcome(this.label);

  final String label;
}

/// 识别结果整体。
class OcrResult {
  const OcrResult({
    required this.blocks,
    required this.outcome,
    this.error,
    this.elapsedMs = 0,
  });

  const OcrResult.failed(String this.error)
    : blocks = const [],
      outcome = OcrOutcome.failed,
      elapsedMs = 0;

  final List<OcrBlock> blocks;
  final OcrOutcome outcome;
  final String? error;
  final int elapsedMs;

  bool get isEmpty => blocks.isEmpty;

  /// 按阅读顺序（先纵后横）排好的块。
  ///
  /// OCR 引擎吐出的顺序按检测框尺寸过滤过，不保证是人的阅读顺序；
  /// 这里按「行」聚一下：纵向落进同一行的按左边排序，行与行按顶边排序。
  static List<OcrBlock> readingOrder(List<OcrBlock> raw) {
    if (raw.isEmpty) return const [];
    final sorted = [...raw]..sort((a, b) => a.centerY.compareTo(b.centerY));
    final lines = <List<OcrBlock>>[];
    for (final block in sorted) {
      final height = (block.bottom - block.top).abs().clamp(1.0, double.infinity);
      final last = lines.isEmpty ? null : lines.last;
      if (last != null) {
        final lastCenter =
            last.fold<double>(0, (sum, b) => sum + b.centerY) / last.length;
        if ((block.centerY - lastCenter).abs() < height * 0.6) {
          last.add(block);
          continue;
        }
      }
      lines.add([block]);
    }
    final out = <OcrBlock>[];
    for (final line in lines) {
      line.sort((a, b) => a.left.compareTo(b.left));
      out.addAll(line);
    }
    return out;
  }

  /// 从块列表推出结局。
  static OcrOutcome outcomeOf(List<OcrBlock> blocks) {
    if (blocks.isEmpty) return OcrOutcome.noText;
    if (blocks.every((b) => b.lowConfidence)) return OcrOutcome.partial;
    return OcrOutcome.success;
  }
}
