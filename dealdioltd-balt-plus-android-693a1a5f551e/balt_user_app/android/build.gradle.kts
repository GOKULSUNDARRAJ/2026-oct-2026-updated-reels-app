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
            compilerOptions {
                jvmTarget.set(
                    when (javaCompat) {
                        "1.8", "8" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_1_8
                        "11" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
                        "17" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                        "21" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
                        else -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.fromTarget(javaCompat)
                    }
                )
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
