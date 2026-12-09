import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val isSkidParkE2eBuild =
    providers.gradleProperty("skidpark-e2e").orNull == "true"
val isLocalRelease =
    providers.gradleProperty("glidlabbet-local-release").orNull == "true"

val uploadKeyPropertiesFile = rootProject.file("key.properties")
val uploadKeyProperties = Properties()
val uploadKeyPassword = providers.environmentVariable("GLIDLABBET_UPLOAD_KEY_PASSWORD")
if (uploadKeyPropertiesFile.isFile) {
    uploadKeyPropertiesFile.inputStream().use { uploadKeyProperties.load(it) }
}

android {
    namespace = "com.krikar.skidpark.skidpark"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.krikar.skidpark.skidpark"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Glidlabbet"
    }

    signingConfigs {
        create("release") {
            keyAlias = uploadKeyProperties.getProperty("keyAlias")
            keyPassword = uploadKeyPassword.orNull
            storeFile = uploadKeyProperties.getProperty("storeFile")?.let { rootProject.file(it) }
            storePassword = uploadKeyPassword.orNull
            storeType = uploadKeyProperties.getProperty("storeType", "PKCS12")
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = if (isSkidParkE2eBuild) ".e2e" else ".dev"
            manifestPlaceholders["appLabel"] =
                if (isSkidParkE2eBuild) "Glidlabbet E2E" else "Glidlabbet Dev"
            if (isSkidParkE2eBuild) {
                versionNameSuffix = "-e2e"
            }
        }
        release {
            if (isLocalRelease) {
                applicationIdSuffix = ".dev"
                manifestPlaceholders["appLabel"] = "Glidlabbet Dev"
                signingConfig = signingConfigs.getByName("debug")
            } else {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

flutter {
    source = "../.."
}
