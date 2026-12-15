/// 应用版本字符串，格式与 `pubspec.yaml` 的 `version:` 一致（`x.y.z+n`）。
///
/// Flutter 构建/测试时会把 `FLUTTER_BUILD_NAME` 与 `FLUTTER_BUILD_NUMBER`
/// 作为 dart-define 注入（默认取 `pubspec.yaml` 的 version，也可被
/// `--build-name` / `--build-number` 覆盖），所以这里不写死版本号，
/// 关于页与备份 manifest 都从这里取。
///
/// 非 Flutter 环境下两个值都为空，返回 `unknown`（备份 manifest 原本的
/// 缺省值也是 `unknown`）。
const String _buildName = String.fromEnvironment('FLUTTER_BUILD_NAME');
const String _buildNumber = String.fromEnvironment('FLUTTER_BUILD_NUMBER');

String get appVersionString {
  final name = _buildName.trim();
  final number = _buildNumber.trim();
  if (name.isEmpty) return 'unknown';
  if (number.isEmpty) return name;
  return '$name+$number';
}
