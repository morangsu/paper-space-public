# Vendored Flutter plugins (Android Built-in Kotlin patch)

这些目录是上游 pub 包的完整副本，仅修改 `android/build.gradle` 以兼容 AGP 9 的
Built-in Kotlin（去掉显式 `apply plugin: 'kotlin-android'`，改用
`kotlin { compilerOptions { ... } }`）。业务代码、Dart API 与许可证文件保持原样。

| 目录 | 上游包 | 版本 | 许可 | 修改 |
|---|---|---|---|---|
| `flutter_tts/` | `flutter_tts` (dlutton/flutter_tts) | 4.2.5 | MIT | 移除 KGP 应用，Kotlin 编译配置改为 built-in 形式 |
| `rusto_flutter/` | `rusto_flutter` (byrizki/rusto-rs) | 0.4.1 | 见包内 LICENSE | 同上；`librusto.so` 仍由 `android/app/src/main/jniLibs/arm64-v8a/` 手工提供 |
| `flutter_onnxruntime/` | `flutter_onnxruntime` (masicai/flutter_onnxruntime) | 1.10.0 | MIT | 移除条件 KGP 应用；保留原 Kotlin/ORT 配置 |

## 为什么需要

- 当前 Flutter 3.50.3 模板默认 `android.builtInKotlin=false`，未来 Flutter 将要求 Built-in Kotlin。
- 上述三个插件的最新 pub 版本仍会在 Gradle 脚本里声明 KGP；在
  `android.builtInKotlin=true` 下会构建失败。
- 项目已显式设置 `android.builtInKotlin=true`、`android.newDsl=false`（新 DSL 仍受
  `audioplayers_android` 等旧插件阻塞，另行处理）。

## 维护规则

1. 升级任一插件前，先检查上游是否已发布 Built-in Kotlin 兼容版；若已兼容，删除本目录对应副本和
   `pubspec.yaml` 的 `dependency_overrides`，回到官方 pub 版本。
2. 升级时只改 `android/build.gradle`，不要改业务代码；保留包内 LICENSE 与 CHANGELOG。
3. 每次升级后运行 `flutter analyze --no-pub`、`flutter test --no-pub`、
   `flutter build apk --release --no-pub`，并确认构建输出不再出现 KGP 警告。
