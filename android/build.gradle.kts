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
// Legacy plugins that predate AGP's required `namespace` (their build files
// still declare only a manifest package). Set it here rather than editing the
// pub cache. Must be registered BEFORE evaluationDependsOn below, which
// evaluates subprojects early. Add entries as new legacy plugins surface.
val legacyPluginNamespaces = mapOf(
    "isar_flutter_libs" to "dev.isar.isar_flutter_libs",
)
subprojects {
    afterEvaluate {
        val namespace = legacyPluginNamespaces[project.name] ?: return@afterEvaluate
        val androidExtension = project.extensions.findByName("android")
            ?: return@afterEvaluate
        try {
            val getter = androidExtension.javaClass.getMethod("getNamespace")
            if (getter.invoke(androidExtension) == null) {
                androidExtension.javaClass
                    .getMethod("setNamespace", String::class.java)
                    .invoke(androidExtension, namespace)
            }
        } catch (_: Exception) {
            // AGP without a settable namespace: leave the build to report it.
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}


tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
