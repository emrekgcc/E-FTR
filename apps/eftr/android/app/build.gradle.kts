import java.util.Properties
import java.net.URI
import java.util.Base64
import groovy.json.JsonSlurper

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") apply false
}

val firebaseConfig = file("google-services.json")
if (firebaseConfig.isFile) {
    apply(plugin = "com.google.gms.google-services")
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
        val defines = dartDefines.get().split(",").map {
            String(Base64.getDecoder().decode(it), Charsets.UTF_8)
        }
        val apiUrl = defines.lastOrNull { it.startsWith("API_BASE_URL=") }?.substringAfter("=")
        val endpoint = apiUrl?.let { runCatching { URI(it) }.getOrNull() }
        check(endpoint != null && endpoint.scheme == "https" && !endpoint.host.isNullOrBlank()
            && endpoint.rawUserInfo == null && endpoint.rawQuery == null && endpoint.rawFragment == null
            && endpoint.rawPath in listOf("", "/") && (endpoint.port == -1 || endpoint.port in 1..65535)) {
            "Android release için API_BASE_URL geçerli bir kök HTTPS adresi olmalı."
        }
        val firebaseKeys = listOf("EFTR_FCM_PROJECT", "EFTR_FCM_APP_ID",
            "EFTR_FCM_API_KEY", "EFTR_FCM_SENDER_ID")
        val firebaseValues = firebaseKeys.map { key ->
            defines.lastOrNull { it.startsWith("$key=") }?.substringAfter("=")
        }
        if (firebaseValues.any { it != null }) {
            check(firebaseValues.all { !it.isNullOrBlank() } && firebaseConfig.isFile) {
                "FCM bildirimli release için dört Firebase ayarı ve app/google-services.json gerekli."
            }
            val config = runCatching {
                JsonSlurper().parse(firebaseConfig) as? Map<*, *>
            }.getOrNull()
            val project = config?.get("project_info") as? Map<*, *>
            val clients = (config?.get("client") as? List<*>).orEmpty()
                .filterIsInstance<Map<*, *>>()
            val client = clients.firstOrNull {
                (it["client_info"] as? Map<*, *>)?.get("mobilesdk_app_id") == firebaseValues[1]
            }
            val apiKeys = (client?.get("api_key") as? List<*>).orEmpty()
                .filterIsInstance<Map<*, *>>()
            check(project?.get("project_id") == firebaseValues[0]
                && project?.get("project_number").toString() == firebaseValues[3]
                && apiKeys.any { it["current_key"] == firebaseValues[2] }) {
                "Firebase istemci ayarları google-services.json ile eşleşmeli."
            }
        }
    }
}

flutter {
    source = "../.."
}
