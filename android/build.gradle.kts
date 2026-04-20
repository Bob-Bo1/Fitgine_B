import org.gradle.api.file.Directory

// Gradle Wrapper 版本（gradle-wrapper.properties 里的 8.14）= 构建工具本身。
// com.android.tools.build:gradle = Android Gradle Plugin（AGP），版本号与 Gradle 不同；不存在「AGP 8.14」与 Gradle 8.14 对齐这一说法。
// 部分插件（如 geolocator_android）在子工程里写死 classpath 'com.android.tools.build:gradle:8.0.2'，会在解析时多拉一份旧 AGP；
// 下面对所有子工程 buildscript 的 classpath 强制与根工程一致，避免混用 8.0.2。
val androidGradlePluginVersion = "8.9.1"

// 部分 Flutter 插件（如 geolocator_android）自带 Groovy build.gradle，在子工程内单独声明
// buildscript { repositories { google() } }，不会继承 settings 的镜像顺序。
// 在此为所有子工程统一前置国内镜像，避免直连 dl.google.com 失败（Connection refused / SSL）。
val mirrorGoogle = "https://maven.aliyun.com/repository/google"
val mirrorPublic = "https://maven.aliyun.com/repository/public"
val mirrorGradlePlugin = "https://maven.aliyun.com/repository/gradle-plugin"

buildscript {
    val kotlinVersion = "2.1.10"
    repositories {
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        google()
        mavenCentral()
    }
    dependencies {
        // 根 buildscript 块无法引用文件级 val，版本号与下方 androidGradlePluginVersion 保持一致
        classpath("com.android.tools.build:gradle:8.9.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

// Match Flutter template: put outputs under <project>/build/ so `flutter run` / `flutter build apk` find APKs.
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    buildscript {
        repositories {
            maven { url = uri(mirrorGoogle) }
            maven { url = uri(mirrorPublic) }
            maven { url = uri(mirrorGradlePlugin) }
            google()
            mavenCentral()
            gradlePluginPortal()
        }
        configurations.classpath {
            resolutionStrategy {
                force("com.android.tools.build:gradle:$androidGradlePluginVersion")
            }
        }
    }
    repositories {
        maven { url = uri(mirrorGoogle) }
        maven { url = uri(mirrorPublic) }
        google()
        mavenCentral()
    }
}

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    afterEvaluate {
        // 根脚本不加载完整 Android DSL 类型，用反射统一 compileSdk（与 app 一致，覆盖 Flutter 插件子工程如 :jni）
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        val target = 36
        val methods = androidExt.javaClass.methods.filter { m ->
            (m.name == "setCompileSdk" || m.name == "setCompileSdkVersion") &&
            m.parameterTypes.size == 1 &&
            (m.parameterTypes[0] == Int::class.javaPrimitiveType ||
            m.parameterTypes[0] == Integer::class.java)
        }
        for (m in methods) {
            try {
                m.invoke(androidExt, target)
                break
            } catch (_: ReflectiveOperationException) {
                // try next
            }
        }
        try {
            val setBt = androidExt.javaClass.methods.firstOrNull {
                it.name == "setBuildToolsVersion" && it.parameterTypes.size == 1
            }
            setBt?.invoke(androidExt, "35.0.0")
        } catch (_: ReflectiveOperationException) {
            // ignore
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register("clean", Delete::class) {
    delete(rootProject.layout.buildDirectory)
}
