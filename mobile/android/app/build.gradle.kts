import java.net.URI
import java.net.URISyntaxException
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingPropertiesFile = providers.environmentVariable("TAMPT_SIGNING_PROPERTIES")
    .map { rootProject.file(it) }
    .getOrElse(rootProject.file("key.properties"))
val signingProperties = Properties().apply {
    if (signingPropertiesFile.isFile) {
        signingPropertiesFile.inputStream().use(::load)
    }
}
val releaseStoreFile = signingProperties.getProperty("storeFile")
    ?.takeIf { it.isNotBlank() }
    ?.let { signingPropertiesFile.parentFile.resolve(it) }

android {
    namespace = "id.ac.unj.kelompok8.tampt"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "id.ac.unj.kelompok8.tampt"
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
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
            storeFile = releaseStoreFile
            storePassword = signingProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val dartDefines = providers.gradleProperty("dart-defines").orElse("")
val validateTamptRelease = tasks.register("validateTamptRelease") {
    doLast {
        val apiUrls = dartDefines.get().split(',').filter(String::isNotEmpty).map {
            try {
                String(Base64.getDecoder().decode(it), Charsets.UTF_8)
            } catch (_: IllegalArgumentException) {
                throw GradleException("Dart defines tidak valid. Jalankan build melalui Flutter.")
            }
        }.filter { it.startsWith("TAMPT_API_URL=") }.map { it.substringAfter('=') }
        val api = try {
            URI(apiUrls.singleOrNull().orEmpty())
        } catch (_: URISyntaxException) {
            null
        }
        if (api == null || !"https".equals(api.scheme, ignoreCase = true) || api.host.isNullOrEmpty() ||
            api.rawUserInfo != null || api.rawQuery != null || api.rawFragment != null ||
            (api.port != -1 && api.port !in 1..65535)
        ) {
            throw GradleException("Build release membutuhkan satu URL backend HTTPS yang valid di TAMPT_API_URL.")
        }

        if (listOf("storeFile", "storePassword", "keyAlias", "keyPassword").any {
            signingProperties.getProperty(it).isNullOrBlank()
        } || releaseStoreFile?.isFile != true) {
            throw GradleException("Build release membutuhkan konfigurasi signing dan keystore yang valid. Periksa key.properties atau TAMPT_SIGNING_PROPERTIES.")
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateTamptRelease)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
