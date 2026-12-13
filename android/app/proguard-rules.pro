# flutter_onnxruntime 需要保留 ONNX Runtime 的 Java 绑定类，
# 否则 release 构建（R8）会把它们裁掉，运行时 ClassNotFound。
-keep class ai.onnxruntime.** { *; }
