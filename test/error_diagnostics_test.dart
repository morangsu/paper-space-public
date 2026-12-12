import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/error/diagnostics.dart';

void main() {
  group('sanitizeDiagnostic', () {
    test('只取首行，丢掉堆栈', () {
      final text = sanitizeDiagnostic(
        'StateError: bad state\n#0      main (package:paper_space/main.dart:12:5)',
      );
      expect(text, 'StateError: bad state');
    });

    test('Windows 路径替换为占位', () {
      final text = sanitizeDiagnostic(r'无法打开 D:\data\paper.db');
      expect(text, contains('<路径>'));
      expect(text, isNot(contains('paper.db')));
    });

    test('Android 内部路径替换为占位', () {
      final text = sanitizeDiagnostic(
        '打开 /data/user/0/io.github.morangsu.paperspace/db 失败',
      );
      expect(text, contains('<路径>'));
      expect(text, isNot(contains('/data/user/0')));
    });

    test('dart 文件名与行号替换为占位', () {
      final text = sanitizeDiagnostic(
        '空指针 at paper_space/lib/core/db.dart:12:5',
      );
      expect(text, contains('<文件>'));
      expect(text, isNot(contains('db.dart')));
    });

    test('空白折叠', () {
      expect(sanitizeDiagnostic('a    b\tc'), 'a b c');
    });

    test('超长截断到 140 字符', () {
      final text = sanitizeDiagnostic(List.filled(200, '字').join());
      expect(text.length, kDiagnosticMaxLength + 1);
      expect(text.endsWith('…'), isTrue);
    });

    test('空消息用占位文案', () {
      expect(sanitizeDiagnostic(''), '（无消息）');
      expect(sanitizeDiagnostic(null), '（无消息）');
    });
  });

  group('diagnosticKind', () {
    test('用异常类型名', () {
      expect(diagnosticKind(StateError('x')), 'StateError');
      expect(diagnosticKind(null), '异常');
    });
  });

  group('DiagnosticsStore', () {
    test('最新在前且超过上限丢最旧', () {
      final store = DiagnosticsStore(maxRecords: 3);
      for (var i = 1; i <= 5; i++) {
        store.record('错误 $i');
      }
      expect(store.records.length, 3);
      expect(store.records.first.message, '错误 5');
      expect(store.records.last.message, '错误 3');
    });

    test('clear 通知监听者，空环不重复通知', () {
      final store = DiagnosticsStore();
      var notifications = 0;
      store.addListener(() => notifications++);
      store.record('坏了');
      expect(notifications, 1);
      store.clear();
      expect(notifications, 2);
      expect(store.isEmpty, isTrue);
      store.clear();
      expect(notifications, 2);
    });
  });

  group('buildDiagnosticReport', () {
    test('包含脱敏摘要且不含本机路径', () {
      final store = DiagnosticsStore()
        ..record(r'打开 D:\tmp\x.db 失败', source: 'async');
      final report = buildDiagnosticReport(
        store: store,
        message: '磁盘空间不足',
        detail: '保存失败，草稿已保留。',
        now: DateTime(2026, 12, 12, 9, 11, 5),
      );
      expect(report, contains('纸间诊断'));
      expect(report, contains('消息：磁盘空间不足'));
      expect(report, contains('最近错误：1 条'));
      expect(report, contains('[async]'));
      expect(report, isNot(contains('tmp')));
    });
  });

  group('installErrorHandlers', () {
    test('记录框架错误并继续交给原有处理函数', () {
      final store = DiagnosticsStore();
      var delegated = 0;
      final original = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) => delegated++;
      addTearDown(() => FlutterError.onError = original);

      installErrorHandlers(store: store);
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('boom')));

      expect(store.records.length, 1);
      expect(store.records.first.source, 'framework');
      expect(store.records.first.kind, 'StateError');
      expect(delegated, 1);
    });
  });
}
