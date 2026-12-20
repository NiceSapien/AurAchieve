allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

subprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        val androidExtension = project.extensions.findByName("android") as? com.android.build.gradle.BaseExtension
        if (androidExtension != null) {
            val targetCompat = androidExtension.compileOptions.targetCompatibility
            if (targetCompat != null) {
                val jvmTargetValue = when (targetCompat.toString()) {
                    "1.8" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_1_8
                    "11" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
                    "17" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                    "21" -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
                    else -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                }
                compilerOptions.jvmTarget.set(jvmTargetValue)
            }
        }
    }
}

subprojects {
    if (name == "flutter_avif_android") {
        // flutter_avif_android 3.1.0 ships identical FlutterAvifPlugin.java and
        // FlutterAvifPlugin.kt files; AGP 9's built-in Kotlin compiles both.
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            exclude("**/FlutterAvifPlugin.kt")
        }
        // flutter_avif_android 3.1.0 pins compileSdk 31, below AndroidX requirements (34+).
        afterEvaluate {
            extensions.findByType(com.android.build.gradle.LibraryExtension::class.java)?.compileSdk = 36
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}