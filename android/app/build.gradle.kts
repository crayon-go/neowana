import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 릴리스 서명 키 정보. android/key.properties에 넣는다 (절대 커밋하지 말 것).
// 파일이 없으면 릴리스도 debug 키로 서명된다 — 로컬 테스트는 되지만
// Play Store 업로드는 거부된다. 실제 출시 전에는 반드시 이 파일을 만들어야 한다.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasSigningKey = keystorePropertiesFile.exists()
if (hasSigningKey) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}

android {
    namespace = "com.mintchoco.neowana"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications가 java.time API를 쓰므로 desugaring이 필요하다.
        // 이걸 빼면 빌드가 실패한다.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.mintchoco.neowana"
        // Flutter 기본값은 24로, google_mobile_ads가 요구하는 23을 이미 넘는다.
        // Flutter를 다운그레이드해 이 값이 23 아래로 내려가면 광고 SDK가 빌드에 실패한다.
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
        if (hasSigningKey) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // key.properties가 있으면 업로드 키로, 없으면 debug 키로 서명한다.
            // 빌드 로그에 어느 쪽으로 서명됐는지 찍어서 debug 키로 만든 AAB를
            // Play Console에 올리려다 반려되는 일을 막는다.
            signingConfig = if (hasSigningKey) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "[너와 나의 운세] android/key.properties가 없어 릴리스를 debug 키로 " +
                        "서명합니다. 이 빌드는 Play Store에 업로드할 수 없습니다."
                )
                signingConfigs.getByName("debug")
            }

            // 코드 축소 + 리소스 축소. 앱 용량이 줄고 디컴파일이 어려워진다.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
