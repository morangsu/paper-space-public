# flutter_onnxruntime 需要保留 ONNX Runtime 的 Java 绑定类，
# 否则 release 构建（R8）会把它们裁掉，运行时 ClassNotFound。
-keep class ai.onnxruntime.** { *; }

# Flutter 引擎通过反射加载由 Flutter 工具生成的插件注册类；
# 开启 R8（isMinifyEnabled = true）时它没有静态引用，必须显式保留。
# 否则 release 启动即崩：ClassNotFoundException: io.flutter.plugins.GeneratedPluginRegistrant
# （实测见优化清单 P2-1）。
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
