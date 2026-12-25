allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// universal_ble 3.5.1's android/build.gradle uses the `kotlin { }` DSL
// (line 69) but never applies the Kotlin Android plugin itself, so
// configuration fails with "Could not find method kotlin()" on AGP 8.x.
// Apply it (version from settings.gradle.kts) as soon as the plugin
// project applies com.android.library, before its script reaches line 69.
subprojects {
    if (name == "universal_ble") {
        pluginManager.withPlugin("com.android.library") {
            apply(plugin = "org.jetbrains.kotlin.android")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
