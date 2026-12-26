plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Preview APKs are isolated from private installs. Never load a personal
// keystore or read its password when creating a preview.
val preview = providers.environmentVariable("SIGMA_PREVIEW").orNull == "1"
val signingDir = file(System.getenv("RALLY_SIGNING_DIR") ?: "${System.getProperty("user.home")}/.local/share/rally-lab/android")

val modelOutput = layout.buildDirectory.dir("generated/reviewModels").get().asFile
val modelFiles = listOf("rtmo_s.onnx", "tracknet3_fp32.onnx")
val prepareReviewModels by tasks.registering(Sync::class) {
    from(rootProject.file("../../badminton_server/models"))
    from(rootProject.file("../../../LICENSE"))
    include(modelFiles + "LICENSE")
    into(modelOutput)
}

android {
    namespace = "cn.rallylab.rally_review"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (preview) "cn.rallylab.rally_review.preview" else "cn.rallylab.rally_review"
        manifestPlaceholders["appLabel"] = if (preview) "Sigma Sports Preview" else "Sigma Sports"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 27
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets.getByName("main").assets.srcDir(modelOutput)
    tasks.named("preBuild") {
        dependsOn(prepareReviewModels)
        doFirst {
            check(modelFiles.all { modelOutput.resolve(it).isFile }) {
                "Run python3 apps/badminton_server/models.py from the repository root first."
            }
        }
    }
    androidResources.noCompress.add("onnx")
    signingConfigs {
        if (!preview) create("privateRelease") {
            val signingSecret = signingDir.resolve("password").takeIf { it.isFile }?.readText()?.trim()
            storeFile = signingDir.resolve("release.p12")
            keyAlias = "rally"
            storePassword = signingSecret
            keyPassword = signingSecret
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = signingConfigs.getByName(if (preview) "debug" else "privateRelease")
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
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.32.0")
}
