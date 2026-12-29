plugins {
    id("com.android.application")
}
android {
    namespace = "@APP_ID@"
    compileSdk = 35
    defaultConfig {
        applicationId = "@APP_ID@"
        minSdk = 24
        targetSdk = 35
        versionCode = @VERSION_CODE@
        versionName = "@VERSION@"
    }
}
dependencies {
    implementation(files("libs/SDL3.jar"))
}
