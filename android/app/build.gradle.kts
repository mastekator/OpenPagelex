import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Without android/key.properties the release APK is left unsigned, which is what CI builds.
val keyProperties =
    rootProject.file("key.properties").takeIf { it.exists() }?.let { file ->
        Properties().apply { file.reader().use { load(it) } }
    }

fun Properties.required(name: String): String =
    getProperty(name)?.takeIf { it.isNotBlank() } ?: error("android/key.properties: $name is missing or empty")

android {
    namespace = "io.github.mastekator.openpagelex"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.mastekator.openpagelex"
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
        if (keyProperties != null) {
            create("release") {
                storeFile = file(keyProperties.required("storeFile"))
                storePassword = keyProperties.required("storePassword")
                keyAlias = keyProperties.required("keyAlias")
                keyPassword = keyProperties.required("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // A separate app: `flutter run` uninstalls an app signed with another key, along with its data.
            applicationIdSuffix = ".debug"
        }
        // Flutter copies `debug` into `profile` before the suffix above is set.
        getByName("profile") {
            applicationIdSuffix = ".debug"
        }
        release {
            signingConfig = signingConfigs.findByName("release")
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
