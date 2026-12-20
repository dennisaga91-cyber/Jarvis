import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val jarvisSigningPropertiesFile = rootProject.file("key.properties")
val jarvisSigningProperties = Properties()
if (jarvisSigningPropertiesFile.exists()) {
    jarvisSigningPropertiesFile.inputStream().use { jarvisSigningProperties.load(it) }
}

android {
    namespace = "com.privateagent.private_agent"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.privateagent.private_agent"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "JARVIS"
    }

    signingConfigs {
        create("stableRelease") {
            val storeFileName = System.getenv("JARVIS_RELEASE_STORE_FILE")
                ?: jarvisSigningProperties.getProperty("storeFile")
            if (!storeFileName.isNullOrBlank()) {
                storeFile = rootProject.file(storeFileName)
                storePassword = System.getenv("JARVIS_RELEASE_STORE_PASSWORD")
                    ?: jarvisSigningProperties.getProperty("storePassword")
                keyAlias = System.getenv("JARVIS_RELEASE_KEY_ALIAS")
                    ?: jarvisSigningProperties.getProperty("keyAlias")
                keyPassword = System.getenv("JARVIS_RELEASE_KEY_PASSWORD")
                    ?: jarvisSigningProperties.getProperty("keyPassword")
            }
        }
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("preview") {
            dimension = "distribution"
            applicationIdSuffix = ".preview"
            manifestPlaceholders["appLabel"] = "JARVIS Preview"
            signingConfig = signingConfigs.getByName("debug")
        }
        create("stable") {
            dimension = "distribution"
            manifestPlaceholders["appLabel"] = "JARVIS"
            signingConfig = signingConfigs.getByName("stableRelease")
        }
    }

    buildTypes {
        release {
            // The flavor supplies its own signing key and package identity.
            // Preview uses the stable CI test key; stable uses the private
            // long-lived release keystore configured through key.properties.
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.21.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
