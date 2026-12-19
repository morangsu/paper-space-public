import 'dart:convert';

import '../cards/dedupe.dart';
import 'models.dart';

final RegExp _questionLabel = RegExp(
  r'^(?:\*\*|__)?(?:Q|Question|问题|问)(?:\*\*|__)?\s*[:：](?![：:])\s*(?:\*\*|__)?\s*(.*)$',
  caseSensitive: false,
);
final RegExp _answerLabel = RegExp(
  r'^(?:\*\*|__)?(?:A|Answer|答案|答)(?:\*\*|__)?\s*[:：](?![：:])\s*(?:\*\*|__)?\s*(.*)$',
  caseSensitive: false,
);
final RegExp _listPrefix = RegExp(r'^(?:[-*+]\s+|\d+[.)]\s+)');
final RegExp _headingPrefix = RegExp(r'^#{1,6}\s*');
final RegExp _blockquotePrefix = RegExp(r'^>\s*');
final RegExp _flashcardTag = RegExp(r'\s*#flashcards?\b', caseSensitive: false);

/// 解析 Markdown / Obsidian 问答文件为卡片行。支持两种确定性写法：
/// 1. 单行 `问题::答案`（可带列表前缀、`#flashcard` 标签）；
/// 2. 块式 `Q:/问题：` 与 `A:/答案：`，答案可跨多行，空行结束一张卡。
///
/// 忽略 YAML frontmatter、标题、代码围栏外的普通正文；不支持标题式卡片，
/// 避免把笔记里的普通段落误导入。
ParsedImport parseMarkdownBytes(List<int> bytes) {
  var text = utf8.decode(bytes, allowMalformed: true);
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final start = _skipFrontMatter(lines);
  final accepted = <ImportRow>[];
  final skipped = <ImportSkip>[];
  var total = 0;
  var unparsedLines = 0;
  var inFence = false;
  String? question;
  List<String>? answerLines;
  var blockStartLine = 0;

  void addRow(String front, String back, int lineNo) {
    total++;
    final f = front.trim();
    final b = back.trim();
    if (f.isEmpty || b.isEmpty) {
      skipped.add(
        ImportSkip(
          index: lineNo,
          reason: ImportSkipReason.invalid,
          detail: '问题或答案为空',
        ),
      );
      return;
    }
    if (containsMediaReference(f) || containsMediaReference(b)) {
      skipped.add(ImportSkip(index: lineNo, reason: ImportSkipReason.media));
      return;
    }
    accepted.add(ImportRow(index: lineNo, front: f, back: b));
  }

  void flushBlock(int lineNo) {
    if (question == null) return;
    addRow(
      question!,
      (answerLines ?? const []).join('\n').trim(),
      blockStartLine == 0 ? lineNo : blockStartLine,
    );
    question = null;
    answerLines = null;
    blockStartLine = 0;
  }

  for (var i = start; i < lines.length; i++) {
    final lineNo = i + 1;
    final raw = lines[i];
    final trimmed = raw.trim();
    final fence = trimmed.startsWith('```') || trimmed.startsWith('~~~');
    if (fence) {
      if (question == null) inFence = !inFence;
      if (question != null) {
        (answerLines ??= []).add(raw);
      }
      continue;
    }
    if (trimmed.isEmpty) {
      if (question != null && answerLines != null) flushBlock(lineNo);
      continue;
    }
    final withoutTag = raw.replaceAll(_flashcardTag, '');
    final taggedText = withoutTag.trim();
    if (taggedText.isEmpty) continue;
    if (inFence) {
      unparsedLines++;
      continue;
    }
    if (question == null && taggedText.startsWith('#')) {
      // 顶层标题只是笔记结构，忽略（Q/A 块内的 # 仍作为答案文本保留）。
      continue;
    }
    final candidate = _stripBlockPrefix(taggedText);
    final qMatch = _questionLabel.firstMatch(candidate);
    final aMatch = _answerLabel.firstMatch(candidate);

    if (qMatch != null) {
      // 新的 Q 行开始；上一张完整的卡先落盘，不完整的记跳过。
      if (question != null) flushBlock(lineNo);
      question = qMatch.group(1) ?? '';
      answerLines = null;
      blockStartLine = lineNo;
      continue;
    }
    if (aMatch != null) {
      if (question == null) {
        unparsedLines++;
        continue;
      }
      answerLines = [aMatch.group(1) ?? ''];
      continue;
    }
    if (question != null) {
      if (answerLines == null) {
        question = '${question!}\n$taggedText';
      } else {
        answerLines!.add(taggedText);
      }
      continue;
    }
    if (inFence) continue;
    if (candidate.startsWith('#')) {
      // 标题作为普通文档结构忽略，避免把笔记标题当成卡片。
      continue;
    }
    final sep = candidate.indexOf('::');
    if (sep >= 0) {
      final front = candidate.substring(0, sep).trim();
      final back = candidate.substring(sep + 2).trim();
      addRow(front, back, lineNo);
      continue;
    }
    unparsedLines++;
  }
  if (question != null) flushBlock(lines.length);

  final warnings = <String>[];
  if (unparsedLines > 0) {
    warnings.add('有 $unparsedLines 行未识别的 Markdown 内容未导入（支持 Q/A 块或 问题::答案）');
  }
  if (accepted.isEmpty && skipped.isEmpty) {
    warnings.add('没有找到可导入的问答：请使用 问题::答案 或 Q:/A: 写法');
  }
  return ParsedImport(
    format: 'markdown',
    total: total,
    accepted: accepted,
    skipped: skipped,
    warnings: warnings,
  );
}

int _skipFrontMatter(List<String> lines) {
  if (lines.isEmpty || lines.first.trim() != '---') return 0;
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line == '---' || line == '...') return i + 1;
  }
  return 0;
}

String _stripBlockPrefix(String line) {
  var value = line.trim();
  value = value.replaceFirst(_blockquotePrefix, '');
  value = value.replaceFirst(_listPrefix, '');
  value = value.replaceFirst(_headingPrefix, '');
  return value.trim();
}
