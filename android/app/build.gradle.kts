plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.example.egg_detection_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.egg_detection_app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        
        // ❌ REMOVED: ndk.abiFilters 
        // Will be handled by --split-per-abi command
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            
            // ❌ DISABLED: Minify causes TensorFlow GPU Delegate error
            // Keep it simple for ML apps
            isMinifyEnabled = false
            isShrinkResources = false
            
            // If you want to try enabling minify later:
            /*
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            */
        }
    }
}

flutter {
    source = "../.."
}