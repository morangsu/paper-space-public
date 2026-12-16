/// 相机初始化闸门：权限弹窗会让生命周期反复 inactive/resumed。
///
/// 没有闸门时 resumed 会再次调用初始化流程，出现两个 CameraController
/// 同时初始化（CameraX 绑定冲突直接崩）；同时需要代次，让页面销毁后
/// 旧的异步结果自行丢弃。
class CameraPrepareGate {
  bool _preparing = false;
  int _epoch = 0;

  bool get preparing => _preparing;
  bool get canStart => !_preparing;

  /// 开始一轮初始化，返回本轮代次。
  int begin() {
    final epoch = ++_epoch;
    _preparing = true;
    return epoch;
  }

  bool isCurrent(int epoch) => epoch == _epoch;

  /// 本轮结束（仅当仍是当前代次时解除占用）。
  void end(int epoch) {
    if (epoch == _epoch) _preparing = false;
  }

  /// 页面销毁/取消：旧轮次的结果不再有效，并解除占用。
  void invalidate() {
    _epoch++;
    _preparing = false;
  }
}

/// 权限类错误：不要降分辨率重试，否则会连续发起多次权限请求，
/// 第二次直接撞「另一个申请正在进行」，用户看到反复弹窗/闪退。
const Set<String> fatalCameraErrorCodes = {
  'CameraAccessDenied',
  'CameraAccessDeniedWithoutPrompt',
  'CameraPermissionsRequestOngoing',
};

bool isFatalCameraError(String code) => fatalCameraErrorCodes.contains(code);
