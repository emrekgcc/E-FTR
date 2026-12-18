import java.util.Properties
import java.net.URI
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.isFile) {
    signingFile.inputStream().use { signingProperties.load(it) }
}
val hasReleaseSigning = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !signingProperties.getProperty(it).isNullOrBlank() }

android {
    namespace = "com.emrekucukgocer.eftr"
    compileSdk = flutter.compileSdkVersion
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
        applicationId = "com.emrekucukgocer.eftr"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = signingProperties.getProperty("storeFile")?.let { rootProject.file(it) }
            storePassword = signingProperties.getProperty("storePassword")
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val dartDefines = providers.gradleProperty("dart-defines").orElse("")
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(hasReleaseSigning) {
            "Android release için android/key.properties dosyasına imza ayarlarını girin."
        }
        val apiUrl = dartDefines.get().split(",").map {
            String(Base64.getDecoder().decode(it), Charsets.UTF_8)
        }.lastOrNull { it.startsWith("API_BASE_URL=") }?.substringAfter("=")
        val endpoint = apiUrl?.let { runCatching { URI(it) }.getOrNull() }
        check(endpoint != null && endpoint.scheme == "https" && !endpoint.host.isNullOrBlank()
            && endpoint.rawUserInfo == null && endpoint.rawQuery == null && endpoint.rawFragment == null
            && endpoint.rawPath in listOf("", "/") && (endpoint.port == -1 || endpoint.port in 1..65535)) {
            "Android release için API_BASE_URL geçerli bir kök HTTPS adresi olmalı."
        }
    }
}

flutter {
    source = "../.."
}
