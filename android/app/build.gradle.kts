import com.android.build.api.artifact.SingleArtifact
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // Kotlin comes from AGP 9 (android.builtInKotlin=true), as Kuber.
    id("com.google.devtools.ksp")
    id("androidx.room")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) keystoreProperties.load(FileInputStream(keystorePropertiesFile))

android {
    namespace = "com.grs.sms"
    // Some AndroidX libraries need 37 to compile. The app still targets 36.
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { buildConfig = true }

    defaultConfig {
        applicationId = "com.grs.sms"
        minSdk = 29
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        // Package only the ABIs Flutter is building (`--target-platform`), as Kuber.
        // Needs `disable-abi-filtering=true` in gradle.properties.
        val abiFor = mapOf("android-arm" to "armeabi-v7a", "android-arm64" to "arm64-v8a", "android-x64" to "x86_64")
        val abis = (project.findProperty("target-platform") as String?)
            ?.split(",")?.mapNotNull { abiFor[it.trim()] }?.takeIf { it.isNotEmpty() } ?: abiFor.values.toList()
        ndk {
            abiFilters.clear()
            // `--split-per-abi` does its own filtering, and the two can't be combined.
            if (project.findProperty("split-per-abi") != "true") abiFilters += abis
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = file(keystoreProperties.getProperty("storeFile"))
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Debug keys until key.properties exists, so a release build can be measured and tried.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    packaging { jniLibs { useLegacyPackaging = true } }
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.maxParallelForks = 2
                it.maxHeapSize = "1g"
            }
        }
    }
}

kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }

room { schemaDirectory("$projectDir/schemas") }

flutter { source = "../.." }

// Unit tests read the merged assets, which Flutter fills in a task Gradle doesn't know they need.
tasks.matching { it.name.contains("UnitTest") }.configureEach {
    if (name.contains("Debug")) dependsOn("copyFlutterAssetsDebug")
}

/** Compares the merged release manifest with permissions-release.txt, so no library can add one unseen. */
abstract class CheckPermissions : DefaultTask() {
    @get:InputFile abstract val manifest: RegularFileProperty
    @get:InputFile abstract val allowed: RegularFileProperty

    @TaskAction
    fun check() {
        val found = Regex("<uses-permission(?:-sdk-23)?\\s[^>]*?android:name=\"([^\"]+)\"")
            .findAll(manifest.get().asFile.readText()).map { it.groupValues[1] }.toSortedSet()
        val want = allowed.get().asFile.readLines().map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("#") }.toSortedSet()
        if (found.isEmpty()) throw GradleException("No permissions found in ${manifest.get()}: the check is broken.")
        if (found != want) throw GradleException(
            "Release permissions changed.\n  Added: ${found - want}\n  Missing: ${want - found}\n" +
                "See build/outputs/logs/manifest-merger-release-report.txt, then drop the library or get approval.",
        )
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { v ->
        val check = tasks.register<CheckPermissions>("checkReleasePermissions") {
            manifest.set(v.artifacts.get(SingleArtifact.MERGED_MANIFEST))
            allowed.set(layout.projectDirectory.file("permissions-release.txt"))
        }
        tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }.configureEach { dependsOn(check) }
    }
}

dependencies {
    val coroutines = "1.11.0"
    val room = "2.8.5"
    implementation(project(":engine"))
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:$coroutines")
    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.room:room-runtime:$room")
    implementation("androidx.room:room-ktx:$room")
    ksp("androidx.room:room-compiler:$room")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("androidx.test:core-ktx:1.6.1")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:$coroutines")
    // integration_test holds the debug app at runner 1.3, and instrumented tests must use the app's version.
    constraints { debugImplementation("androidx.test:runner:1.6.2") }
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:$coroutines")
}
