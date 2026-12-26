import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "xyz.star201.lemonlite"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "xyz.star201.lemonlite"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24  // dynamic_color 1.9 要求 minSdk >= 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // ---- 签名 ----
    //
    // 优先级：
    //   1) key.properties（正式签名，CI Secrets 写入，不入库）
    //   2) 仓库里的测试 keystore client/android/app/lemonlite-test.keystore
    //      （口令固定，保证 CI 打的包可覆盖安装）
    //   3) debug 签名（兜底，本机随手构建也能跑通）
    val keystoreProperties = Properties()
    val keystoreFile = rootProject.file("key.properties")
    if (keystoreFile.exists()) {
        keystoreFile.inputStream().use { keystoreProperties.load(it) }
    }
    val testKeystoreFile = file("lemonlite-test.keystore")
    val useFormal = keystoreFile.exists()
    val useTest = !useFormal && testKeystoreFile.exists()

    signingConfigs {
        if (useFormal) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        } else if (useTest) {
            create("release") {
                keyAlias = "lemonlite"
                keyPassword = "lemonlite_test"
                storeFile = testKeystoreFile
                storePassword = "lemonlite_test"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                useFormal -> signingConfigs.getByName("release")
                useTest -> signingConfigs.getByName("release")
                else -> signingConfigs.getByName("debug")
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
