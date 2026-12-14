import java.io.FileInputStream
import java.util.Properties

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

android {
    namespace = "io.github.morangsu.paperspace"
    compileSdk = flutter.compileSdkVersion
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
            isMinifyEnabled = false
            isShrinkResources = false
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
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // 与上方的 isCoreLibraryDesugaringEnabled 配套，缺一不可。
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
