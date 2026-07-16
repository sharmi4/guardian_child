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

// flutter_background_service_android 6.3.1 ships without ic_bg_service_small — patch before compile
subprojects {
    if (project.name == "flutter_background_service_android") {
        val resDir = project.file("src/main/res/drawable")
        val iconFile = project.file("src/main/res/drawable/ic_bg_service_small.xml")
        val patchIcon = rootProject.file("patches/ic_bg_service_small.xml")

        tasks.register("ensureBgServiceIcon") {
            doLast {
                resDir.mkdirs()
                if (patchIcon.exists()) {
                    patchIcon.copyTo(iconFile, overwrite = true)
                }
            }
        }
        afterEvaluate {
            tasks.findByName("preBuild")?.dependsOn("ensureBgServiceIcon")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
