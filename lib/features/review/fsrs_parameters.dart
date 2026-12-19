import 'package:fsrs/fsrs.dart' as fsrs;

/// FSRS-6 参数（21 个）的解析/校验/格式化。
///
/// 校验边界沿用当前 `fsrs` 2.0.1 调度器使用的上下界，确保导入或优化器
/// 产出的参数在写入牌组配置后一定能被 [FsrsV6Engine] 接受。
const int fsrs6ParameterCount = 21;

/// 牌组生效参数：自定义优先，否则使用现有 `fsrs` 包的默认权重。
List<double> effectiveFsrsParameters(List<double>? custom) =>
    custom == null ? fsrs.defaultParameters : List<double>.unmodifiable(custom);

/// 返回 null 表示合法；否则返回面向用户的错误说明。
String? validateFsrsParameters(List<double>? parameters) {
  if (parameters == null) return null;
  if (parameters.length != fsrs6ParameterCount) {
    return 'FSRS-6 权重必须恰好 $fsrs6ParameterCount 个数字（当前 ${parameters.length} 个）';
  }
  for (var i = 0; i < parameters.length; i++) {
    final value = parameters[i];
    if (!value.isFinite) {
      return '第 ${i + 1} 个权重不是有限数字';
    }
    final lower = fsrs.lowerBoundsParameters[i];
    final upper = fsrs.upperBoundsParameters[i];
    if (value < lower || value > upper) {
      return '第 ${i + 1} 个权重 $value 超出允许范围 [$lower, $upper]';
    }
  }
  return null;
}

/// 解析外部粘贴的权重：支持 JSON 数组、逗号/空格/分号/换行分隔的 21 个数字。
({List<double>? parameters, String? error}) parseFsrsParameters(String raw) {
  var text = raw.trim();
  if (text.isEmpty) {
    return (parameters: null, error: '请输入 21 个权重数字');
  }
  if (text.startsWith('[') && text.endsWith(']')) {
    text = text.substring(1, text.length - 1).trim();
  } else if (text.startsWith('[') || text.endsWith(']')) {
    return (parameters: null, error: '权重数组的方括号不完整');
  }
  final parts = text
      .split(RegExp(r'[\s,，;；]+'))
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) {
    return (parameters: null, error: '请输入 21 个权重数字');
  }
  final values = <double>[];
  for (var i = 0; i < parts.length; i++) {
    final value = double.tryParse(parts[i]);
    if (value == null || !value.isFinite) {
      return (parameters: null, error: '第 ${i + 1} 个不是有效数字：${parts[i]}');
    }
    values.add(value);
  }
  final error = validateFsrsParameters(values);
  if (error != null) return (parameters: null, error: error);
  return (parameters: List<double>.unmodifiable(values), error: null);
}

/// 复制/导出用的逗号分隔文本（可直接粘贴回 Anki/FSRS 工具或本页导入框）。
String encodeFsrsParameters(List<double> parameters) =>
    parameters.map((value) => value.toString()).join(', ');
