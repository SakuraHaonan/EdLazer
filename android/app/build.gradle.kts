import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningProperties = Properties().apply {
    val propertiesFile = rootProject.file("ci-signing.properties")
    check(propertiesFile.isFile) {
        "Missing android/ci-signing.properties. Release APKs must use the fixed EdLazer keystore."
    }
    propertiesFile.inputStream().use { load(it) }
}

android {
    namespace = "org.haonan.edlazer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.haonan.edlazer"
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
        create("release") {
            val alias = releaseSigningProperties.getProperty("keyAlias")
            val keyPass = releaseSigningProperties.getProperty("keyPassword")
            val storePass = releaseSigningProperties.getProperty("storePassword")
            val store = file(releaseSigningProperties.getProperty("storeFile"))
            check(
                !alias.isNullOrBlank() &&
                    !keyPass.isNullOrBlank() &&
                    !storePass.isNullOrBlank() &&
                    store.isFile,
            ) {
                "android/ci-signing.properties must point at the fixed EdLazer release keystore."
            }
            keyAlias = alias
            keyPassword = keyPass
            storePassword = storePass
            storeFile = store
        }
    }

    buildTypes {
        release {
            // This is the upgrade identity. A different certificate makes Android
            // reject the install over an existing org.haonan.edlazer package.
            signingConfig = signingConfigs.getByName("release")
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
