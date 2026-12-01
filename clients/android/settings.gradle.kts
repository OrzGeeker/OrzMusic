pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        // 官方 OrzAudioCore AAR 由 script/update-audio-core-android.sh 落到 libs/
        flatDir { dirs("libs") }
    }
}

rootProject.name = "OrzMusic"
include(":app", ":core")
