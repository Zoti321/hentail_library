import com.flutter.gradle.FlutterPluginConstants
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hasReleaseKeystore =
    keystorePropertiesFile.exists().also { exists ->
        if (exists) {
            keystoreProperties.load(FileInputStream(keystorePropertiesFile))
        }
    }

android {
    namespace = "com.zoti321.hentailibrary"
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
        applicationId = "com.zoti321.hentailibrary"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseKeystore) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (hasReleaseKeystore) {
                    signingConfigs.getByName("release")
                } else {
                    // Local release builds without key.properties still use debug keys.
                    signingConfigs.getByName("debug")
                }
        }
    }
}

// Match dependency JNI libraries to the Flutter engines actually selected by
// this invocation. Flutter's default filter includes all supported ABIs even
// when --target-platform selects only one; an AAR must not advertise an ABI
// without a matching Flutter/FRB application. Reuse this SDK's own mapping.
val selectedFlutterAbis =
    (providers.gradleProperty("target-platform").orNull?.split(",")
        ?: FlutterPluginConstants.DEFAULT_PLATFORMS).map { platform ->
        FlutterPluginConstants.PLATFORM_ARCH_MAP[platform]
            ?: throw GradleException("Unsupported Flutter target-platform: $platform")
    }.toSet()

androidComponents {
    finalizeDsl { extension ->
        // AGP rejects ndk.abiFilters combined with per-ABI splits. Flutter
        // already limits each split to its selected target platforms.
        if (!extension.splits.abi.isEnable) {
            extension.defaultConfig.ndk.abiFilters.clear()
            extension.defaultConfig.ndk.abiFilters.addAll(selectedFlutterAbis)
        }
    }
}

val syncLauncherIcons =
    tasks.register("syncLauncherIcons") {
        val icons = fileTree("../../assets/icons/android") {
            include("mipmap-*/ic_launcher*.png", "mipmap-*/ic_launcher*.xml")
            include("drawable/eromi_launcher_*.xml", "values/eromi_icon_colors.xml")
        }
        val resRoot = file("src/main/res")
        inputs.files(icons)
        doLast {
            // Overlay only launcher files. Other resources in res belong to the runner.
            copy {
                from(icons)
                into(resRoot)
            }
        }
    }

tasks.named("preBuild").configure { dependsOn(syncLauncherIcons) }

flutter {
    source = "../.."
}

// Android uses one Maven runtime for every ABI, including x86_64 emulators.
// ORT's versioned C API14 remains backwards compatible. 1.22 supports 16 KiB
// pages; disable the plugin's older ARM-only JNI copies rather than pickFirst.
project(":onnxruntime").plugins.withId("com.android.library") {
    project(":onnxruntime").extensions.configure<com.android.build.gradle.LibraryExtension> {
        sourceSets.getByName("main").jniLibs.setSrcDirs(emptyList<String>())
    }
}
dependencies {
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.22.0")
}
