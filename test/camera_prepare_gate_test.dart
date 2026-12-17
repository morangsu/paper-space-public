import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/features/ocr/camera_prepare_gate.dart';

/// 相机权限/初始化竞态的可测核心。
/// - 并发调用 begin 时第二个被拒绝（初始化进行中）；
/// - invalidate 后旧轮次结果失效；
/// - 权限类错误判定为致命（不降档重试）。
void main() {
  test('初始化进行中拒绝第二次开始，结束后可再次开始', () {
    final gate = CameraPrepareGate();
    expect(gate.canStart, isTrue);
    final first = gate.begin();
    expect(gate.preparing, isTrue);
    expect(gate.canStart, isFalse);
    expect(gate.isCurrent(first), isTrue);
    gate.end(first);
    expect(gate.preparing, isFalse);
    final second = gate.begin();
    expect(second, greaterThan(first));
    expect(gate.isCurrent(first), isFalse);
    expect(gate.isCurrent(second), isTrue);
  });

  test('invalidate 让旧轮次失效并解除占用', () {
    final gate = CameraPrepareGate();
    final epoch = gate.begin();
    gate.invalidate();
    expect(gate.isCurrent(epoch), isFalse);
    expect(gate.preparing, isFalse);
    final next = gate.begin();
    expect(gate.isCurrent(next), isTrue);
  });

  test('过期的 end 不会误清新一轮的占用', () {
    final gate = CameraPrepareGate();
    final a = gate.begin();
    final b = gate.begin(); // 直接 begin 模拟新一轮
    gate.end(a);
    expect(gate.preparing, isTrue, reason: '旧轮次 end 不应清掉当前轮次');
    gate.end(b);
    expect(gate.preparing, isFalse);
  });

  test('权限类错误码判定为致命，其他错误不致命', () {
    expect(isFatalCameraError('CameraAccessDenied'), isTrue);
    expect(isFatalCameraError('CameraAccessDeniedWithoutPrompt'), isTrue);
    expect(isFatalCameraError('CameraPermissionsRequestOngoing'), isTrue);
    expect(isFatalCameraError('NoSupportedSurfaceCombination'), isFalse);
  });
}
