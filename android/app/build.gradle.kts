import com.google.gms.googleservices.GoogleServicesPlugin.MissingGoogleServicesStrategy
import groovy.json.JsonSlurper
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// Closed-app notifications need src/<brand>/google-services.json, kept out of
// git. A brand without one still builds, without those notifications.
googleServices {
    missingGoogleServicesStrategy = MissingGoogleServicesStrategy.WARN
}

// One product flavor per brands/<id>/brand.json. To add an organization, add a
// folder there (see README.md); nothing in this file changes.
data class Brand(val id: String, val applicationId: String)

val brands: List<Brand> = rootProject.file("../brands").listFiles().orEmpty()
    .filter { it.resolve("brand.json").exists() }
    .sortedBy { it.name }
    .map {
        val json = JsonSlurper().parse(it.resolve("brand.json"), "UTF-8") as Map<*, *>
        Brand(it.name, json["applicationId"] as String)
    }

/** The brand's own upload key (android/keys/<id>.properties), or the shared one. */
fun signingFor(brand: Brand): Properties? =
    listOf("keys/${brand.id}.properties", "key.properties")
        .map { rootProject.file(it) }
        .firstOrNull { it.exists() }
        ?.let { file -> Properties().apply { file.inputStream().use { load(it) } } }

android {
    namespace = "com.acczite.nutraite"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Health Connect SDK (connect-client:1.1.0) requires API 26+.
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "brand"
    productFlavors {
        brands.forEach { brand ->
            val keys = signingFor(brand)
            create(brand.id) {
                dimension = "brand"
                // The Play Store package name: permanent once uploaded.
                applicationId = brand.applicationId
                signingConfig = if (keys != null) {
                    signingConfigs.create(brand.id) {
                        // Relative paths start at the android folder.
                        storeFile = rootProject.file(keys.getProperty("storeFile").trim())
                        storePassword = keys.getProperty("storePassword").trim()
                        keyAlias = keys.getProperty("keyAlias").trim()
                        keyPassword = keys.getProperty("keyPassword").trim()
                    }
                } else {
                    // For testing only: Google Play refuses the debug key.
                    signingConfigs.getByName("debug")
                }
            }
        }
    }

    buildTypes {
        release {
            // Signed with the flavor's key, chosen above.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

// The flavor sets the package, icon and native splash; the dart-defines set the
// name, colours and logos inside the app. Refuse to build when they disagree,
// so one organization's app can never carry another's branding.
val dartBrand: String? = (findProperty("dart-defines") as String?)
    ?.split(",")
    ?.map { String(Base64.getDecoder().decode(it)) }
    ?.firstOrNull { it.startsWith("BRAND_ID=") }
    ?.substringAfter("=")

gradle.taskGraph.whenReady {
    brands.forEach { brand ->
        val name = brand.id.replaceFirstChar { it.uppercase() }
        val building = allTasks.any {
            it.project == project && it.name.matches(Regex("compileFlutterBuild$name(Debug|Profile|Release)"))
        }
        if (building && dartBrand != brand.id) {
            throw GradleException(
                "Flavor '${brand.id}' was built with the branding of '${dartBrand ?: "nobody"}'. " +
                    "Use: dart run tool/brand.dart run|apk|aab ${brand.id}"
            )
        }
    }
}

// This step can miss freshly compiled Dart code and pack the previous build's, so
// it always runs in full. tool/brand.dart checks the result.
tasks.configureEach {
    if (name.matches(Regex("merge.*JniLibFolders"))) {
        outputs.upToDateWhen { false }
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.health.connect:connect-client:1.1.0")
}
