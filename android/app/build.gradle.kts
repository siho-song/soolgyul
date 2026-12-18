import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // Reads google-services.json, the Firebase project the app counts usage in.
    id("com.google.gms.google-services")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release builds are signed with the upload key described in android/key.properties
// (gitignored): storeFile, storePassword, keyAlias, keyPassword. Debug builds never use it.
// Flutter hands every --dart-define to Gradle as a comma-separated list of base64 "KEY=VALUE".
// The Kakao login redirect scheme in the manifest must match KAKAO_NATIVE_APP_KEY of the same build.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.filter { it.isNotBlank() }
        ?.map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
        ?.associate { it.substringBefore("=") to it.substringAfter("=", "") }
        ?: emptyMap()
val kakaoNativeAppScheme = dartDefines["KAKAO_NATIVE_APP_SCHEME"] ?: ""

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "com.fitkle.soolgyul"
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
        applicationId = "com.fitkle.soolgyul"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 8.0, the oldest version the error-reporting library
        // (sentry_flutter) runs on.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["kakaoNativeAppScheme"] =
            kakaoNativeAppScheme.ifEmpty { "kakao-scheme-not-configured" }
        // Meta's ad measurement reads these as string resources (a bare
        // number in the manifest would be read as an integer). Empty leaves
        // Meta off: the app never starts it without an app id.
        resValue("string", "facebook_app_id", dartDefines["META_APP_ID"] ?: "")
        resValue("string", "facebook_client_token", dartDefines["META_CLIENT_TOKEN"] ?: "")
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    // The picture model is read where it lies in the app, which a packed
    // file cannot be (MainActivity.pictureModel).
    androidResources {
        noCompress += "onnx"
    }

    // A store build without Meta's app id never starts Meta, so it leaves
    // out the advertising ID that Meta's library asks for.
    if (dartDefines["META_APP_ID"].isNullOrEmpty()) {
        sourceSets.getByName("release").manifest.srcFile("src/withoutMeta/AndroidManifest.xml")
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else null
            // Added to the rules Flutter and the libraries bring.
            proguardFile("proguard-rules.pro")
        }
    }
}

val pictureModelFile = file("src/main/assets/photo_model/siglip2-base-patch16-224.onnx")

// Fail release packaging early instead of producing an unsigned or mis-configured build;
// debug builds are unaffected.
tasks.configureEach {
    if (name == "assembleRelease" || name == "bundleRelease") {
        doFirst {
            if (!keystorePropertiesFile.exists()) {
                throw GradleException(
                    "android/key.properties is missing: release builds must be signed with the upload key.",
                )
            }
            if (kakaoNativeAppScheme.isEmpty()) {
                throw GradleException(
                    "KAKAO_NATIVE_APP_SCHEME is missing: build with --dart-define-from-file=config/env/production.env.",
                )
            }
            // Missing, or only a Git LFS pointer in a checkout without git-lfs.
            if (pictureModelFile.length() < 1_000_000) {
                throw GradleException(
                    "The picture model is missing from src/main/assets/photo_model: run 'git lfs pull' and build again.",
                )
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // On-device label text recognition for the taste-fit search. The Korean
    // model also reads Latin script; the Japanese one reads sake brands.
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    // Runs the bottle detector (assets/models/bottle_detector.onnx) and the
    // picture model (src/main/assets/photo_model/) at the
    // iPhone app's version. 1.32.0 adds a telemetry provider that starts
    // with the app: read a newer package's manifest before moving to it.
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.28.0")
}
