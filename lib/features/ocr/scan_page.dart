import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import 'camera_prepare_gate.dart';
import '../ocr/ocr_engine.dart';
import '../ocr/ocr_result.dart';

/// 扫描取景（v3.4 契约 §2.5 / §2.16 的入口页）。
///
/// 结构照契约：顶栏（返回 + 「扫描文字」+ 相册）／取景区／底部（相册·快门·重拍）。
/// 状态机：未拍摄 → 已拍摄 → 识别中（进度）→ 识别失败（重试）。
///
/// 为什么是「拍一张 → 停住 → 识别」而不是逐帧实时识别：
/// 实时链路要一帧一帧跑 FFI，真机上既烫又抖，而且契约只要求四个取景状态。
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key});

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

enum _ScanStage { idle, captured, recognizing, failed }

class _ScanPageState extends ConsumerState<ScanPage> with WidgetsBindingObserver {
  CameraController? _controller;
  _ScanStage _stage = _ScanStage.idle;
  String? _imagePath;
  String? _error;
  String? _permissionNote;
  final _prepareGate = CameraPrepareGate();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prepareCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prepareGate.invalidate();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 切后台必须释放相机：不释放的话回前台再开会在部分机型上直接黑屏。
    if (state == AppLifecycleState.inactive) {
      final controller = _controller;
      _controller = null;
      unawaited(controller?.dispose());
    } else if (state == AppLifecycleState.resumed) {
      // 权限弹窗关闭后的 resumed 也会走到这里。若初始化还在等权限结果，
      // 不能再起一轮；等原流程完成即可。
      if (_stage == _ScanStage.idle && _controller == null && !_prepareGate.preparing) {
        _prepareCamera();
      }
    }
  }

  /// 打开相机。
  ///
  /// 权限**不单独申请**：camera 插件在 initialize() 里会自己发起系统弹窗，
  /// 拒绝时抛 CameraException(CameraAccessDenied)。这样不用引
  /// permission_handler（它 13.x 要求 compileSdk 37，本工程是 36）。
  Future<void> _prepareCamera() async {
    if (!_prepareGate.canStart) return;
    final epoch = _prepareGate.begin();
    try {
      final cameras = await availableCameras();
      if (!mounted || !_prepareGate.isCurrent(epoch)) return;
      if (cameras.isEmpty) {
        setState(() => _permissionNote = '这台设备没有可用相机，用下面的「相册」选图吧。');
        return;
      }
      // 优先后置：扫描的是纸面。cameras.first 在部分机型上是前摄，
      // 拿前摄去看纸面既别扭，也更容易撞下面那个 surface 组合问题。
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // 分辨率逐级降级重试。
      //
      // 真机上 high(1280x720) 会抛 CameraX 的
      // 「No supported surface combination ... attempting to bind too many use cases」
      // ——这台设备的相机对不同用例的尺寸组合有限制，预览 + 拍照 + 分析
      // 三个 surface 在同一档尺寸下配不出来。降一档就能配上。
      final controller = await _openWithFallback(camera);
      if (!mounted || !_prepareGate.isCurrent(epoch)) {
        await controller?.dispose();
        return;
      }
      if (controller == null) {
        setState(() => _permissionNote = '这台设备的相机打不开，请用下面的「相册」选图识别。');
        return;
      }
      setState(() {
        _controller = controller;
        _permissionNote = null;
      });
    } on CameraException catch (e) {
      if (!mounted || !_prepareGate.isCurrent(epoch)) return;
      setState(() {
        _permissionNote = switch (e.code) {
          'CameraAccessDenied' =>
            '没有相机权限，可以用下面的「相册」选图识别；'
                '也可以去系统设置里给纸间开后重进这一页。',
          'CameraAccessDeniedWithoutPrompt' =>
            '相机权限被永久拒绝，只能去系统设置里开。',
          'CameraPermissionsRequestOngoing' =>
            '相机权限申请还在进行中，稍等片刻后点「重试」。',
          _ => '相机打不开：${e.description ?? e.code}',
        };
      });
    } catch (e) {
      if (!mounted || !_prepareGate.isCurrent(epoch)) return;
      setState(() => _permissionNote = '相机打不开：$e');
    } finally {
      _prepareGate.end(epoch);
    }
  }

  /// 依次尝试 high → medium → low，返回第一个能初始化的控制器。
  ///
  /// 尺寸组合是设备相关的：同一份代码在不同机型上能开的档位不一样，
  /// 与其写死一档再逐个机型打补丁，不如让它在运行时自己退。
  Future<CameraController?> _openWithFallback(CameraDescription camera) async {
    const presets = [
      ResolutionPreset.high,
      ResolutionPreset.medium,
      ResolutionPreset.low,
    ];
    Object? lastError;
    for (final preset in presets) {
      final controller = CameraController(
        camera,
        preset,
        enableAudio: false,
      );
      try {
        await controller.initialize();
        return controller;
      } on CameraException catch (e) {
        lastError = e;
        await controller.dispose();
        // 权限类错误不要再降分辨率重试：每试一次都会再发一次权限请求，
        // 第二次直接撞「另一个申请正在进行」，用户看到的是反复弹窗/闪退。
        if (isFatalCameraError(e.code)) {
          rethrow;
        }
      } catch (e) {
        lastError = e;
        await controller.dispose();
      }
    }
    if (!mounted) return null;
    setState(() => _permissionNote = '相机打不开：$lastError');
    return null;
  }

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      final shot = await controller.takePicture();
      if (!mounted) return;
      setState(() {
        _imagePath = shot.path;
        _stage = _ScanStage.captured;
        _error = null;
      });
      await controller.pausePreview();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _ScanStage.failed;
        _error = '拍照失败：$e';
      });
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _imagePath = picked.path;
        _stage = _ScanStage.captured;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _ScanStage.failed;
        _error = '选图失败：$e';
      });
    }
  }

  Future<void> _retake() async {
    setState(() {
      _stage = _ScanStage.idle;
      _imagePath = null;
      _error = null;
    });
    // 从「相册」进来的图没有相机控制器：切到相册 App 时 lifecycle 是
    // inactive，那时已经把相机释放了。所以重拍要顺带把相机重新打开，
    // 否则会停在一个点不动的快门按钮上。
    if (_controller == null) {
      await _prepareCamera();
    } else {
      await _controller!.resumePreview();
    }
  }

  Future<void> _recognize() async {
    final path = _imagePath;
    if (path == null) return;
    setState(() {
      _stage = _ScanStage.recognizing;
      _error = null;
    });
    final result = await OcrEngine.instance.recognize(path);
    if (!mounted) return;
    if (result.outcome == OcrOutcome.failed) {
      setState(() {
        _stage = _ScanStage.failed;
        _error = result.error ?? '识别失败';
      });
      return;
    }
    // 结果页拿到图 + 文本块；页面自己负责勾选与填入字段。
    await context.push('/scan/result', extra: (path: path, result: result));
    if (!mounted) return;
    if (_stage == _ScanStage.recognizing) {
      setState(() => _stage = _ScanStage.captured);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(t),
            Expanded(child: _viewport(t)),
            _bottomBar(t),
          ],
        ),
      ),
    );
  }

  Widget _topBar(PaperTheme t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            color: Colors.white,
            onPressed: () => context.pop(),
            icon: const Icon(Icons.arrow_back),
          ),
          const Expanded(
            child: Text(
              '扫描文字',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: '相册',
            color: Colors.white,
            onPressed: _stage == _ScanStage.recognizing ? null : _pickFromGallery,
            icon: const Icon(Icons.photo_library_outlined),
          ),
        ],
      ),
    );
  }

  Widget _viewport(PaperTheme t) {
    if (_stage == _ScanStage.recognizing) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Colors.white),
          const SizedBox(height: 18),
          Text(
            '正在识别…',
            style: TextStyle(color: t.colors.onAccent, fontSize: 13),
          ),
          const SizedBox(height: 6),
          const Text(
            '第一次识别要解包模型，会慢一点',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      );
    }
    if (_imagePath != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(_imagePath!), fit: BoxFit.contain),
          if (_stage == _ScanStage.failed)
            Container(
              color: Colors.black54,
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.orange, size: 36),
                    const SizedBox(height: 12),
                    Text(
                      _error ?? '识别失败',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    final controller = _controller;
    if (_permissionNote != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined,
                  color: Colors.white38, size: 42),
              const SizedBox(height: 14),
              Text(
                _permissionNote!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              // 契约 §2.5 说「拒绝后去设置开启」。本工程没引
              // permission_handler（13.x 要 compileSdk 37），拿不到
              // 「已永久拒绝」这个状态，所以给「重试」：用户从系统设置
              // 回来点一下即可，比给一个打不开系统页面的按钮诚实。
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _prepareCamera,
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(child: CameraPreview(controller)),
        // 取景框：契约要求的四角框（不是裁切，只是视觉引导）。
        IgnorePointer(child: CustomPaint(painter: _ViewfinderPainter())),
      ],
    );
  }

  Widget _bottomBar(PaperTheme t) {
    final captured = _imagePath != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _circleAction(
            icon: Icons.photo_library_outlined,
            label: '相册',
            onTap: _pickFromGallery,
          ),
          if (!captured)
            // 快门要有语义：纯 Container 读屏软件读不到，自动化测试也点不中。
            Semantics(
              button: true,
              label: '拍照',
              child: GestureDetector(
                onTap: _controller == null ? null : _shoot,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _controller == null ? Colors.white24 : Colors.white,
                    border: Border.all(color: Colors.white54, width: 3),
                  ),
                ),
              ),
            )
          else
            FilledButton.icon(
              onPressed: _stage == _ScanStage.recognizing ? null : _recognize,
              icon: const Icon(Icons.text_fields, size: 18),
              label: const Text('识别'),
            ),
          if (captured)
            _circleAction(
              icon: Icons.replay,
              label: '重拍',
              onTap: _retake,
            )
          else
            const SizedBox(width: 56),
        ],
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: label,
          color: Colors.white,
          onPressed: onTap,
          icon: Icon(icon),
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
      ],
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final rect = Rect.fromLTWH(
      size.width * 0.1,
      size.height * 0.18,
      size.width * 0.8,
      size.height * 0.5,
    );
    const arm = 28.0;
    // 四角而不是整框：整框压在图上看不清文字，四角足够指认取景范围。
    for (final corner in [
      (rect.topLeft, const Offset(1, 1)),
      (rect.topRight, const Offset(-1, 1)),
      (rect.bottomLeft, const Offset(1, -1)),
      (rect.bottomRight, const Offset(-1, -1)),
    ]) {
      final p = corner.$1;
      canvas.drawLine(p, p.translate(arm * corner.$2.dx, 0), paint);
      canvas.drawLine(p, p.translate(0, arm * corner.$2.dy), paint);
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) => false;
}
