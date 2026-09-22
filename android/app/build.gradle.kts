import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Defaults to android/key.properties; never commit signing secrets.
// -PneowanaSigningProperties=<path> replaces the default (no fallback).
// Relative override paths resolve from android/; storeFile still resolves from android/app/.
// Defer errors until release validation so debug builds need no signing configuration.
val keystoreProperties = Properties()
val signingPropertiesLoaded = runCatching {
    val signingPropertiesFile = rootProject.file(
        providers.gradleProperty("neowanaSigningProperties").getOrElse("key.properties")
    )
    require(signingPropertiesFile.isFile)
    signingPropertiesFile.inputStream().use { keystoreProperties.load(it) }
}.isSuccess
val releaseStoreFile = keystoreProperties.getProperty("storeFile")
    ?.takeIf { it.isNotBlank() }
    ?.let { runCatching { file(it) }.getOrNull() }

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    group = "verification"
    description = "Checks release signing properties and keystore availability without building a release."
    doLast {
        if (!signingPropertiesLoaded) {
            throw GradleException(
                "Release signing requires a readable, valid signing properties file. " +
                    "Provide android/key.properties or -PneowanaSigningProperties=<path>; " +
                    "see android/key.properties.example. Debug signing is never used for release."
            )
        }
        val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .filter { keystoreProperties.getProperty(it).isNullOrBlank() }
        if (missing.isNotEmpty()) {
            throw GradleException(
                "Release signing properties are missing required non-blank fields: ${missing.joinToString()}."
            )
        }
        if (releaseStoreFile?.isFile != true || !releaseStoreFile.canRead()) {
            throw GradleException(
                "Release signing storeFile must point to an existing, readable keystore file. " +
                    "Relative storeFile paths resolve from android/app/, not the properties file directory."
            )
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateReleaseSigning)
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
        create("release") {
            storeFile = releaseStoreFile
            storePassword = keystoreProperties.getProperty("storePassword")
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")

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
