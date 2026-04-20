val flutterSdkPath: String = run {
    val localProperties = java.io.File(settingsDir, "local.properties")
    val properties = java.util.Properties()
    if (localProperties.exists()) {
        localProperties.inputStream().use { properties.load(it) }
    }
    properties.getProperty("flutter.sdk")
        ?: System.getenv("FLUTTER_ROOT")
        ?: error("flutter.sdk not set in local.properties and FLUTTER_ROOT is not set")
}

// Same URL as Flutter Gradle plugin (FlutterPlugin.kt): io.flutter:* must resolve here,
// not from google() / dl.google.com.
// If downloads fail: set env FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn (China mirror).
val flutterDownloadMavenUrl: String = run {
    val engineRealmFile = java.io.File(flutterSdkPath, "bin/cache/engine.realm")
    var realm = ""
    if (engineRealmFile.exists()) {
        realm = engineRealmFile.readText().trim()
        if (realm.isNotEmpty()) realm += "/"
    }
    val storageBase =
        System.getenv("FLUTTER_STORAGE_BASE_URL") ?: "https://storage.googleapis.com"
    "$storageBase/${realm}download.flutter.io"
}

pluginManagement {
    // pluginManagement has its own scope: resolve SDK path again for includeBuild
    val flutterSdkForInclude: String = run {
        val localProperties = java.io.File(settingsDir, "local.properties")
        val properties = java.util.Properties()
        if (localProperties.exists()) {
            localProperties.inputStream().use { properties.load(it) }
        }
        properties.getProperty("flutter.sdk")
            ?: System.getenv("FLUTTER_ROOT")
            ?: error("flutter.sdk not set in local.properties and FLUTTER_ROOT is not set")
    }
    includeBuild("$flutterSdkForInclude/packages/flutter_tools/gradle")

    repositories {
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.9.1" apply false
    id("org.jetbrains.kotlin.android") version "2.1.10" apply false
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
    repositories {
        maven { url = uri(flutterDownloadMavenUrl) }
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        google()
        mavenCentral()
    }
}

rootProject.name = "fitgenie_b"
include(":app")
