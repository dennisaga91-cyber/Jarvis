plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val jarvisStableReleaseEnabled =
    providers.gradleProperty("jarvisStableRelease").orNull == "true"
val stableReleaseTaskRequested = gradle.startParameter.taskNames.any { taskName ->
    taskName.contains("stable", ignoreCase = true) &&
        taskName.contains("release", ignoreCase = true)
}

if (stableReleaseTaskRequested && !jarvisStableReleaseEnabled) {
    throw GradleException(
        "Stable JARVIS APKs must never use the preview/debug key. Configure the persistent release signing secrets."
    )
}
val jarvisReleaseKeystorePath = System.getenv("ANDROID_RELEASE_KEYSTORE_PATH")
val jarvisReleaseStorePassword = System.getenv("ANDROID_RELEASE_STORE_PASSWORD")
val jarvisReleaseKeyAlias = System.getenv("ANDROID_RELEASE_KEY_ALIAS")
val jarvisReleaseKeyPassword = System.getenv("ANDROID_RELEASE_KEY_PASSWORD")

if (jarvisStableReleaseEnabled && listOf(
        jarvisReleaseKeystorePath,
        jarvisReleaseStorePassword,
        jarvisReleaseKeyAlias,
        jarvisReleaseKeyPassword
    ).any { it.isNullOrBlank() }
) {
    throw GradleException(
        "Stable JARVIS releases require all ANDROID_RELEASE_* signing environment variables."
    )
}

android {
    namespace = "com.privateagent.private_agent"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications (java.time APIs on older devices).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.privateagent.private_agent"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // minSdk 26: foreground-service types, gesture APIs and notification channels
        // all behave consistently from Android 8.0 upwards.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (jarvisStableReleaseEnabled) {
            create("jarvisStable") {
                storeFile = file(jarvisReleaseKeystorePath!!)
                storePassword = jarvisReleaseStorePassword
                keyAlias = jarvisReleaseKeyAlias
                keyPassword = jarvisReleaseKeyPassword
            }
        }
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("preview") {
            dimension = "distribution"
            applicationIdSuffix = ".preview"
            manifestPlaceholders["appLabel"] = "J.A.R.V.I.S. Preview – DSA Edition"
        }
        create("stable") {
            dimension = "distribution"
            manifestPlaceholders["appLabel"] = "J.A.R.V.I.S. – DSA Edition"
        }
    }

    buildTypes {
        release {
            // Preview builds use the stable CI debug key. Production builds must
            // opt in to an independently generated, persistent private key.
            signingConfig = if (jarvisStableReleaseEnabled) {
                signingConfigs.getByName("jarvisStable")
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

flutter {
    source = "../.."
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    // Google's on-device language-model runtime. The multi-GB model is
    // downloaded separately into app-private storage after user consent.
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.21.0")
    // Required by flutter_local_notifications for java.time support below API 26+.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
