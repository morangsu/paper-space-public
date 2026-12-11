import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 时间注入点：domain/data 不直接调用 DateTime.now()，便于 DST / 跨日测试。
abstract interface class Clock {
  /// 一律返回 UTC 时间，引擎只接受 UTC。
  DateTime now();
}

final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// 可注入的假时钟（测试用）。
final class FakeClock implements Clock {
  FakeClock(this._now);
  DateTime _now;

  set now_(DateTime value) => _now = value;

  void advance(Duration d) => _now = _now.add(d);

  @override
  DateTime now() => _now;
}

final clockProvider = Provider<Clock>((ref) => const SystemClock());
