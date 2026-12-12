import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// 一条脱敏诊断记录：只保留来源、异常类型与截断后的一句话。
///
/// 设计文档 §11 的「日志脱敏」是硬要求——禁止把卡片正文、笔记内容写进日志。
/// 因此这里既不记录堆栈，也不落盘：只在内存里保留最近若干条，供 /error 页展示。
@immutable
class DiagnosticRecord {
  const DiagnosticRecord({
    required this.at,
    required this.source,
    required this.kind,
    required this.message,
  });

  final DateTime at;

  /// framework（Flutter 框架）/ async（未捕获异步）/ build（release 渲染兜底）/ app。
  final String source;

  /// 异常类型名，例如 `StateError`。
  final String kind;

  /// 已脱敏、已截断的消息（不含堆栈与文件路径）。
  final String message;

  String get summary => '$kind：$message';
}

/// 内存环上限：足够看清「最近发生了什么」，又不至于把内存当日志用。
const int kDiagnosticMaxRecords = 20;

/// 单条消息保留的最大字符数。
const int kDiagnosticMaxLength = 140;

// 路径类信息一律替换成占位：崩溃信息里的本机路径对排查没帮助，却会泄露环境。
final RegExp _winPath = RegExp(r'[A-Za-z]:\\[^\s]+');
final RegExp _unixPath = RegExp(
  r'/(?:data|storage|home|Users|var|tmp|system)/[^\s]+',
);
final RegExp _fileRef = RegExp(r'[\w./\\-]*\.dart(?::\d+(?::\d+)?)?');
final RegExp _blank = RegExp(r'\s+');

/// 把异常对象折成一行可展示、可粘贴的脱敏摘要。
///
/// - 只取首行：丢掉堆栈；
/// - 路径替换为 `<路径>` / `<文件>`；
/// - 空白折叠，超过 [maxLength] 截断。
String sanitizeDiagnostic(
  Object? error, {
  int maxLength = kDiagnosticMaxLength,
}) {
  final raw = error == null ? '' : (error is String ? error : '$error');
  var text = raw.split('\n').first.trim();
  text = text
      .replaceAll(_winPath, '<路径>')
      .replaceAll(_unixPath, '<路径>')
      .replaceAll(_fileRef, '<文件>');
  text = text.replaceAll(_blank, ' ').trim();
  if (text.length > maxLength) {
    text = '${text.substring(0, maxLength)}…';
  }
  return text.isEmpty ? '（无消息）' : text;
}

/// 异常类型名；没有类型信息时退化为「异常」。
String diagnosticKind(Object? error) {
  if (error == null) return '异常';
  final name = error.runtimeType.toString();
  return name.isEmpty ? '异常' : name;
}

/// 最近错误的内存环，最新在前；[clear] 与 [record] 都会通知监听者。
class DiagnosticsStore extends ChangeNotifier {
  DiagnosticsStore({this.maxRecords = kDiagnosticMaxRecords});

  final int maxRecords;

  final List<DiagnosticRecord> _records = <DiagnosticRecord>[];

  List<DiagnosticRecord> get records =>
      List<DiagnosticRecord>.unmodifiable(_records);

  bool get isEmpty => _records.isEmpty;

  DiagnosticRecord record(
    Object? error, {
    String source = 'app',
    DateTime? at,
    String? kind,
  }) {
    final entry = DiagnosticRecord(
      at: at ?? DateTime.now(),
      source: source,
      kind: kind ?? diagnosticKind(error),
      message: sanitizeDiagnostic(error),
    );
    _records.insert(0, entry);
    if (_records.length > maxRecords) {
      _records.removeRange(maxRecords, _records.length);
    }
    notifyListeners();
    return entry;
  }

  void clear() {
    if (_records.isEmpty) return;
    _records.clear();
    notifyListeners();
  }
}

/// 全局单例；测试请自建 [DiagnosticsStore] 注入，避免共享状态。
final DiagnosticsStore diagnostics = DiagnosticsStore();

bool _handlersInstalled = false;

/// 安装全局错误钩子。
///
/// 记录之后仍把错误交回原有处理路径（[FlutterError.presentError]），所以 debug 下的
/// 红屏与控制台输出不变；release 下额外用友好占位替代默认灰块。
/// 重复调用无副作用。
void installErrorHandlers({
  DiagnosticsStore? store,
  bool overrideErrorWidget = true,
}) {
  if (_handlersInstalled) return;
  _handlersInstalled = true;
  final target = store ?? diagnostics;

  final previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    target.record(details.exception, source: 'framework');
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    target.record(error, source: 'async');
    // false：交回默认处理（打印/终止），不吞掉致命错误。
    return false;
  };

  if (overrideErrorWidget && kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      target.record(details.exception, source: 'build');
      return const _ReleaseErrorBox();
    };
  }
}

/// release 下的渲染占位：不依赖 Theme/MediaQuery（错误可能发生在它们之上）。
class _ReleaseErrorBox extends StatelessWidget {
  const _ReleaseErrorBox();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFF141110),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '这块内容没能画出来（已记录，可到设置 → 故障页查看）',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFF07A66), fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}

/// 拼出可粘贴的诊断文本（全部经过脱敏）。
String buildDiagnosticReport({
  DiagnosticsStore? store,
  String? message,
  String? detail,
  DateTime? now,
}) {
  final target = store ?? diagnostics;
  final stamp = formatStamp(now ?? DateTime.now());
  final buffer = StringBuffer()
    ..writeln('纸间诊断 · $stamp')
    ..writeln('来源：故障页 /error');
  if (message != null && message.trim().isNotEmpty) {
    buffer.writeln('消息：${sanitizeDiagnostic(message)}');
  }
  if (detail != null && detail.trim().isNotEmpty) {
    buffer.writeln('详情：${sanitizeDiagnostic(detail, maxLength: 200)}');
  }
  buffer.writeln('最近错误：${target.records.length} 条');
  for (final entry in target.records) {
    buffer.writeln(
      '${formatStamp(entry.at)} [${entry.source}] ${entry.summary}',
    );
  }
  return buffer.toString().trimRight();
}

/// 时刻文案：当天只给 HH:mm:ss，跨天补 MM-dd（与卡片历史同一口径）。
String formatStamp(DateTime at) {
  String two(int value) => value.toString().padLeft(2, '0');
  final now = DateTime.now();
  final clock = '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  final sameDay =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return sameDay ? clock : '${two(at.month)}-${two(at.day)} $clock';
}
