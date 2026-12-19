import java.io.FileInputStream
import java.util.Properties
import java.util.zip.ZipFile

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 签名材料放在仓库外（../.secrets/），这里只读 android/key.properties；
// 没有该文件时回退到 debug 签名，保证 clone 下来就能 flutter run。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// v3.24：两个插件各自带 ONNX Runtime，但版本不同（flutter_onnxruntime 的
// onnxruntime-android 1.28.0 / sherpa_onnx 的 1.28.2，符号版本不兼容）。
// 这里在构建期从 AAR 取 1.28.0 的 libonnxruntime.so，并把 sherpa c-api 的
// 符号版本从 1.28.2 对齐到 1.28.0；生成物不进仓库。
val patchedSherpaJniDir = layout.buildDirectory.dir("patched-sherpa-jni")

android {
    namespace = "io.github.morangsu.paperspace"
    // flutter_local_notifications 23.x 要求 compileSdk >= 37；本机已装 SDK 37。
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // v3.12：flutter_local_notifications 用了 java.time（zonedSchedule 要按
        // 本地时区算触发时刻），在 minSdk 24 上必须开 desugaring 才能用。
        // 不开的话 Gradle 会直接拒绝构建（CheckAarMetadata 报错）。
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.morangsu.paperspace"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 只打真机在用的 ABI。
        //
        // libonnxruntime.so 单份就有 20–35MB，三个 ABI 全打等于白白多出 84MB
        // （release 包因此从 69MB 涨到 163MB）。手机上 armeabi-v7a / x86_64
        // 根本不会用到：v7a 是 32 位老机器，x86_64 只有模拟器吃。
        //
        // 需要跑模拟器时临时加回来，或改用 --split-per-abi 出多包。
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            // 规则文件必须显式接上：以前只放了 proguard-rules.pro，
            // 但 gradle 里没有 proguardFiles，等于一张废纸。
            // 现在 minify 是关的，规则不生效；一旦开启，ONNX 的 JNI 绑定
            // 会因 R8 裁剪而 ClassNotFound，必须靠这几条 keep 顶住。
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    // v3.24：flutter_onnxruntime（bge 向量）和 sherpa_onnx（Kokoro 离线 TTS）
    // 各自带了 libonnxruntime.so，会在这里 mergeNativeLibs 冲突。
    // 两者都是 ONNX Runtime 1.28.x；先让 AGP 选一份，构建后再核对实际版本。
    packaging {
        jniLibs {
            pickFirsts.add("lib/arm64-v8a/libonnxruntime.so")
            pickFirsts.add("lib/armeabi-v7a/libonnxruntime.so")
            pickFirsts.add("lib/x86/libonnxruntime.so")
            pickFirsts.add("lib/x86_64/libonnxruntime.so")
        }
    }

    sourceSets {
        getByName("main") {
            jniLibs.srcDir(patchedSherpaJniDir.get().asFile)
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

val onnxRuntimeAar by configurations.creating {
    isCanBeResolved = true
    isCanBeConsumed = false
    isTransitive = false
}

dependencies {
    // 与上方的 isCoreLibraryDesugaringEnabled 配套，缺一不可。
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // 与 flutter_onnxruntime 当前使用的版本保持一致；只用于构建期取 AAR 里的
    // libonnxruntime.so，不参与运行时依赖解析。
    onnxRuntimeAar("com.microsoft.onnxruntime:onnxruntime-android:1.28.0")
}

val patchSherpaNativeLibs by tasks.registering {
    description = "把 sherpa c-api 对齐到 flutter_onnxruntime 的 ONNX Runtime 1.28.0"
    outputs.dir(patchedSherpaJniDir)
    outputs.upToDateWhen { false }

    doLast {
        val outDir = patchedSherpaJniDir.get().asFile
        if (outDir.exists()) outDir.deleteRecursively()
        val abiDir = File(outDir, "arm64-v8a").apply { mkdirs() }

        val aar = onnxRuntimeAar.resolve().firstOrNull {
            it.name.startsWith("onnxruntime-android-") && it.name.endsWith(".aar")
        } ?: throw GradleException("找不到 onnxruntime-android AAR")
        ZipFile(aar).use { zip ->
            val entry = zip.getEntry("jni/arm64-v8a/libonnxruntime.so")
                ?: throw GradleException("AAR 里没有 arm64-v8a/libonnxruntime.so")
            zip.getInputStream(entry).use { input ->
                File(abiDir, "libonnxruntime.so").outputStream().use { output ->
                    input.copyTo(output)
                }
            }
        }

        val sherpaProject = rootProject.findProject(":sherpa_onnx_android_arm64")
            ?: throw GradleException("找不到 sherpa_onnx_android_arm64 插件工程")
        val source = sherpaProject.file(
            "src/main/jniLibs/arm64-v8a/libsherpa-onnx-c-api.so",
        )
        if (!source.exists()) {
            throw GradleException("找不到 sherpa c-api：${source.absolutePath}")
        }

        val ortBytes = File(abiDir, "libonnxruntime.so").readBytes()
        val versionPattern = Regex("VERS_[0-9]+\\.[0-9]+\\.[0-9]+")
        val sourceBytes = source.readBytes()
        val sourceText = String(sourceBytes, Charsets.ISO_8859_1)
        val targetText = String(ortBytes, Charsets.ISO_8859_1)
        val sourceVersion = versionPattern.find(sourceText)?.value
            ?: throw GradleException("sherpa c-api 里没有 ONNX Runtime 符号版本")
        val targetVersion = versionPattern.find(targetText)?.value
            ?: throw GradleException("AAR 的 libonnxruntime.so 里没有符号版本")
        if (sourceVersion.length != targetVersion.length) {
            throw GradleException(
                "ONNX Runtime 符号版本长度不一致（$sourceVersion -> $targetVersion），无法原地对齐",
            )
        }
        val targetName = targetVersion.toByteArray(Charsets.ISO_8859_1)

        fun u16(b: ByteArray, o: Int): Int =
            (b[o].toInt() and 0xff) or ((b[o + 1].toInt() and 0xff) shl 8)
        fun u32(b: ByteArray, o: Int): Long =
            u16(b, o).toLong() or (u16(b, o + 2).toLong() shl 16)
        fun u64(b: ByteArray, o: Int): Long =
            u32(b, o) or (u32(b, o + 4) shl 32)
        fun w32(b: ByteArray, o: Int, v: Long) {
            b[o] = (v and 0xff).toByte()
            b[o + 1] = ((v ushr 8) and 0xff).toByte()
            b[o + 2] = ((v ushr 16) and 0xff).toByte()
            b[o + 3] = ((v ushr 24) and 0xff).toByte()
        }
        fun elfHash(name: String): Long {
            var h = 0L
            for (c in name) {
                h = (h shl 4) + c.code
                val g = h and 0xf0000000L
                if (g != 0L) h = h xor (g ushr 24)
                h = h and g.inv()
            }
            return h and 0xffffffffL
        }

        if (sourceBytes.size < 64 || sourceBytes[4].toInt() != 2 || sourceBytes[5].toInt() != 1) {
            throw GradleException("sherpa c-api 不是 64 位小端 ELF")
        }
        val shoff = u64(sourceBytes, 0x28).toInt()
        val shentsize = u16(sourceBytes, 0x3A)
        val shnum = u16(sourceBytes, 0x3C)
        var verneedOff = -1
        var verneedSize = 0
        var verneedLink = -1
        for (i in 0 until shnum) {
            val base = shoff + i * shentsize
            if (u32(sourceBytes, base + 4) == 0x6ffffffeL) {
                verneedOff = u64(sourceBytes, base + 24).toInt()
                verneedSize = u64(sourceBytes, base + 32).toInt()
                verneedLink = u32(sourceBytes, base + 40).toInt()
            }
        }
        if (verneedOff < 0 || verneedLink < 0) {
            throw GradleException("sherpa c-api 里没有 .gnu.version_r")
        }
        val dynstrHeader = shoff + verneedLink * shentsize
        val dynstrOff = u64(sourceBytes, dynstrHeader + 24).toInt()
        val patched = sourceBytes.copyOf()
        val targetHash = elfHash(targetVersion)
        var replaced = 0
        var vnPos = verneedOff
        val vnEnd = verneedOff + verneedSize
        while (vnPos < vnEnd) {
            val cnt = u16(patched, vnPos + 2)
            val auxRel = u32(patched, vnPos + 8).toInt()
            val next = u32(patched, vnPos + 12).toInt()
            var auxPos = vnPos + auxRel
            for (j in 0 until cnt) {
                val nameRel = u32(patched, auxPos + 8).toInt()
                val namePos = dynstrOff + nameRel
                var nameEnd = namePos
                while (nameEnd < patched.size && patched[nameEnd].toInt() != 0) nameEnd++
                val currentName = String(
                    patched,
                    namePos,
                    nameEnd - namePos,
                    Charsets.ISO_8859_1,
                )
                if (currentName == sourceVersion) {
                    w32(patched, auxPos, targetHash)
                    targetName.copyInto(patched, namePos)
                    replaced++
                }
                val anext = u32(patched, auxPos + 12).toInt()
                if (anext == 0) break
                auxPos += anext
            }
            if (next == 0) break
            vnPos += next
        }
        if (replaced == 0) {
            throw GradleException("没有找到 sherpa c-api 的 ONNX Runtime 版本依赖")
        }
        val patchedText = String(patched, Charsets.ISO_8859_1)
        if (patchedText.contains(sourceVersion)) {
            throw GradleException("补丁后仍残留旧 ONNX Runtime 符号版本 $sourceVersion")
        }
        File(abiDir, "libsherpa-onnx-c-api.so").writeBytes(patched)
    }
}

tasks.matching { it.name == "preBuild" }.configureEach {
    dependsOn(patchSherpaNativeLibs)
}

flutter {
    source = "../.."
}
