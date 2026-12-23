// Pure logic: sorting, money, delivery, rules. A plain JVM module, so an Android import doesn't compile.
plugins { id("org.jetbrains.kotlin.jvm") }

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }

dependencies {
    testImplementation("junit:junit:4.13.2")
}

tasks.test {
    maxHeapSize = "1g"
    testLogging { showStandardStreams = true }
    inputs.dir("$rootDir/../tool/corpus")
    systemProperty("corpus", "$rootDir/../tool/corpus")
}
