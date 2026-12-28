pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

include(":app")

gradle.beforeProject {
    if (path == ":app" && rootProject.file("../.env").isFile) {
        val sdk = java.util.Properties().apply {
            rootProject.file("local.properties").inputStream().use { load(it) }
        }.getProperty("flutter.sdk")
        val dart = if (File.separatorChar == '\\') "dart.exe" else "dart"
        val existing = findProperty("dart-defines")?.toString().orEmpty()
        val local = providers.exec {
            commandLine("$sdk/bin/cache/dart-sdk/bin/$dart",
                rootProject.file("../scripts/cloud_defines.dart"), existing)
        }.standardOutput.asText.get().trim()
        if (local.isNotEmpty()) {
            extensions.extraProperties["dart-defines"] =
                listOf(existing, local).filter { it.isNotEmpty() }.joinToString(",")
        }
    }
}
