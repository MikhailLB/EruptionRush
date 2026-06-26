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

    // -----------------------------------------------------------------
    // Force every Android library subproject to compile against the
    // same compileSdk as the app (36). A handful of plugin releases
    // (e.g. file_picker 8.x) still ship with compileSdk = 34 while
    // their transitive deps such as `flutter_plugin_android_lifecycle`
    // require 36, which Gradle's CheckAarMetadata otherwise rejects.
    //
    // The override MUST be registered BEFORE the eager
    // `evaluationDependsOn(":app")` block — once a subproject is
    // evaluated, Gradle refuses to attach an `afterEvaluate` action.
    // -----------------------------------------------------------------
    afterEvaluate {
        extensions
            .findByType(com.android.build.gradle.LibraryExtension::class.java)
            ?.apply {
                if ((compileSdk ?: 0) < 36) {
                    compileSdk = 36
                }
            }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
