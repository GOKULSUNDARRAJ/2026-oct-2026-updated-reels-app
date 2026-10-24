allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.projectDirectory.dir("../build")
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newBuildDir = rootProject.layout.projectDirectory.dir("../build")
    if (project.name == "app") {
        project.layout.buildDirectory.value(newBuildDir.dir(project.name))
    }
    project.evaluationDependsOn(":app")
}

// Align JVM compilation targets to Java compatibility targets dynamically for each subproject
subprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        val javaCompat = project.extensions.findByType<com.android.build.gradle.BaseExtension>()
            ?.compileOptions?.targetCompatibility?.toString()
        if (javaCompat != null) {
            kotlinOptions {
                jvmTarget = when (javaCompat) {
                    "1.8" -> "1.8"
                    "8" -> "1.8"
                    "17" -> "17"
                    "21" -> "21"
                    else -> javaCompat
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
