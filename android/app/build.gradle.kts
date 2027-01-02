plugins {
    id("com.android.application")
    id("kotlin-android")
    // Le greffon Gradle Flutter doit être appliqué après ceux d'Android et de Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.foo_transfert"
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
        // TODO: Définir un identifiant d'application unique
        // (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.foo_transfert"
        // Vous pouvez modifier ces valeurs selon les besoins de l'application.
        // Pour en savoir plus : https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Ajouter votre propre configuration de signature pour la version de production.
            // Les clés de débogage sont utilisées pour permettre `flutter run --release`.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
