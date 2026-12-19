import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("jvm") version "2.3.20"
    kotlin("plugin.serialization") version "2.3.20"
    application
}

group = "app.stoep"
version = "0.1.0"

val ktorVersion = "3.4.1"

repositories {
    mavenCentral()
}

dependencies {
    implementation("io.ktor:ktor-server-core:$ktorVersion")
    implementation("io.ktor:ktor-server-netty:$ktorVersion")
    implementation("io.ktor:ktor-server-content-negotiation:$ktorVersion")
    implementation("io.ktor:ktor-server-call-logging:$ktorVersion")
    implementation("io.ktor:ktor-server-status-pages:$ktorVersion")
    implementation("io.ktor:ktor-serialization-kotlinx-json:$ktorVersion")
    implementation("io.ktor:ktor-client-core:$ktorVersion")
    implementation("io.ktor:ktor-client-java:$ktorVersion")
    implementation("io.ktor:ktor-client-content-negotiation:$ktorVersion")
    implementation("org.postgresql:postgresql:42.7.4")
    implementation("com.zaxxer:HikariCP:6.2.1")
    implementation("org.xerial:sqlite-jdbc:3.46.1.3")
    implementation("ch.qos.logback:logback-classic:1.5.32")

    testImplementation(kotlin("test"))
    testImplementation("org.bouncycastle:bcpkix-jdk18on:1.80")
    testImplementation("io.ktor:ktor-server-test-host:$ktorVersion")
    testImplementation("io.ktor:ktor-client-mock:$ktorVersion")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

application {
    mainClass = "app.stoep.ApplicationKt"
}

tasks.named<JavaExec>("run") {
    // Reads backend/.env relative to the project directory.
    workingDir = projectDir
}

// The import job (see imports/ImportJob.kt). Reads backend/.env like the server.
for (step in listOf("layers", "schools", "tilesets", "all")) {
    tasks.register<JavaExec>("import" + step.replaceFirstChar { it.uppercase() }) {
        group = "stoep"
        description = "Layer import job: $step"
        classpath = sourceSets.main.get().runtimeClasspath
        mainClass = "app.stoep.imports.ImportJobKt"
        args(step)
        workingDir = projectDir
    }
}

tasks.test {
    useJUnitPlatform()
}
