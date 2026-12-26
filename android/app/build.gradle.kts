import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// What the app was built with. Flutter passes it on as a list of texts in Base64.
val isForPlay = (findProperty("dart-defines") as String?).orEmpty().split(",")
    .any { String(Base64.getDecoder().decode(it)) == "PLAY=true" }

android {
    namespace = "app.rooklab"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.rooklab"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // The key of the published app, which CI has. Android installs an update only if it is signed
        // with the same key as the app that is there.
        System.getenv("ROOKLAB_KEYSTORE")?.let { keystore ->
            create("release") {
                storeFile = file(keystore)
                storePassword = System.getenv("ROOKLAB_KEYSTORE_PASSWORD")
                keyAlias = "rooklab"
                keyPassword = storePassword
            }
        }
    }

    // Google Play installs new versions itself, and forbids the permission for it.
    if (isForPlay) sourceSets["release"].manifest.srcFile("src/play/AndroidManifest.xml")

    packaging {
        // multistockfish brings three engines. These are for Lichess's variants and for a larger net.
        jniLibs.excludes += listOf(
            "**/libmultistockfish_chess.so",
            "**/libmultistockfish_variant.so",
        )
    }

    buildTypes {
        release {
            // Without that key, the debug key makes `flutter run --release` work.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
