plugins {
    kotlin("jvm") version "2.3.21"
    kotlin("plugin.serialization") version "2.3.21"
    application
}
repositories { mavenCentral() }
kotlin { jvmToolchain(21) }
val ktor = "3.4.0"
dependencies {
    implementation("io.ktor:ktor-server-netty:$ktor")
    implementation("io.ktor:ktor-server-content-negotiation:$ktor")
    implementation("io.ktor:ktor-serialization-kotlinx-json:$ktor")
    implementation("io.ktor:ktor-server-status-pages:$ktor")
    implementation("com.auth0:java-jwt:4.5.0")
    implementation("javazoom:jlayer:1.0.1")
    implementation("com.twelvemonkeys.imageio:imageio-webp:3.12.0")
    implementation("org.postgresql:postgresql:42.7.5")
    implementation("ch.qos.logback:logback-classic:1.5.16")
    testImplementation("io.ktor:ktor-server-test-host:$ktor")
    testImplementation("com.squareup.okhttp3:okhttp:4.12.0")
    testImplementation(kotlin("test-junit"))
}
application { mainClass.set("melody.MainKt") }
