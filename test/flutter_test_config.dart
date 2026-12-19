import 'dart:async';

import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_models.dart';

/// 所有单测使用低成本 Argon2id，避免并发测试同时运行多份 64 MiB KDF；
/// 需要验证生产参数的用例在 sync_crypto_test.dart 中显式传参。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugSetDefaultSyncKdf(
    const SyncKdfParams.argon2id(
      memoryKiB: 1024,
      iterations: 1,
      parallelism: 1,
    ),
  );
  await testMain();
}
