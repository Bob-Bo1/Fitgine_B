import com.flutter.gradle.tasks.FlutterTask
import groovy.json.JsonSlurper
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.fitgenie_b"
    // androidx.core 1.17+ / browser 1.9+ 要求 compileSdk ≥ 36；AGP 8.9+ 搭配 Build Tools 35+
    compileSdk = 36
    buildToolsVersion = "35.0.0"
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.fitgenie_b"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

// 在 Flutter 编译前把 tool/recognition_secrets.json 拷入 assets/recognition_runtime.json。
// 调试时主机同步的 kernel 往往不带 String.fromEnvironment，应用改为从 Asset 读 Token（见 RecognitionCredentials.preloadRuntimeSecrets）。
val repoRootForAssets: File = rootProject.projectDir.parentFile
val prepareRecognitionRuntimeAsset =
    tasks.register("prepareRecognitionRuntimeAsset") {
        group = "fitgenie"
        val src = File(repoRootForAssets, "tool/recognition_secrets.json")
        val dest = File(repoRootForAssets, "assets/recognition_runtime.json")
        doLast {
            dest.parentFile.mkdirs()
            if (src.isFile) {
                src.copyTo(dest, overwrite = true)
            } else {
                dest.writeText(
                    "{\"RECOGNITION_ENDPOINT\":\"\",\"RECOGNITION_API_KEY\":\"\"," +
                        "\"WEATHER_ENDPOINT\":\"\",\"WEATHER_API_KEY\":\"\"," +
                        "\"DASHSCOPE_API_KEY\":\"\"," +
                        "\"OUTFIT_RECOMMENDATION_ENDPOINT\":\"\",\"OUTFIT_RECOMMENDATION_API_KEY\":\"\"," +
                        "\"VIRTUAL_TRYON_COZE_URL\":\"\",\"VIRTUAL_TRYON_API_KEY\":\"\"}\n",
                )
            }
            logger.lifecycle(
                "FitGenie: 已准备 assets/recognition_runtime.json（存在 secrets: ${src.isFile}）",
            )
        }
    }

tasks.matching { it.name.startsWith("compileFlutterBuild") }.configureEach {
    dependsOn(prepareRecognitionRuntimeAsset)
}

// 直接覆盖每个 FlutterTask 的 dartDefines，不依赖 project.findProperty（与 -P 优先级、不可变 Map 等问题无关）。
tasks.withType<FlutterTask>().configureEach {
    val repoRoot = rootProject.projectDir.parentFile
    val secrets = File(repoRoot, "tool/recognition_secrets.json")
    if (!secrets.isFile) {
        return@configureEach
    }
    try {
        val raw = JsonSlurper().parse(secrets) as? Map<*, *>
        val keys = listOf(
            "RECOGNITION_ENDPOINT",
            "RECOGNITION_API_KEY",
            "WEATHER_ENDPOINT",
            "WEATHER_API_KEY",
            "DASHSCOPE_API_KEY",
            "DASHSCOPE_ENDPOINT",
            "QWEN_IMAGE_MODEL",
            "OUTFIT_RECOMMENDATION_ENDPOINT",
            "OUTFIT_RECOMMENDATION_API_KEY",
            "VIRTUAL_TRYON_COZE_URL",
            "VIRTUAL_TRYON_API_KEY",
        )
        val segments = mutableListOf<String>()
        for (key in keys) {
            val value = raw?.get(key)?.toString()?.trim()
            if (!value.isNullOrEmpty()) {
                val pair = "$key=$value"
                segments.add(
                    Base64.getEncoder().encodeToString(
                        pair.toByteArray(StandardCharsets.UTF_8),
                    ),
                )
            }
        }
        if (segments.isEmpty()) {
            return@configureEach
        }
        val fromTask = dartDefines?.toString()?.trim().orEmpty()
        val fromProp = project.findProperty("dart-defines")?.toString()?.trim().orEmpty()
        val existing = fromTask.ifEmpty { fromProp }
        val appended = segments.joinToString(",")
        val merged = if (existing.isEmpty()) appended else "$existing,$appended"
        dartDefines = merged
        logger.lifecycle(
            "FitGenie: 已合并 dart-defines（键数 ${segments.size}，总长度 ${merged.length}）",
        )
    } catch (e: Exception) {
        logger.warn("FitGenie: 合并 dart-defines 失败 — ${e.message}")
    }
}
