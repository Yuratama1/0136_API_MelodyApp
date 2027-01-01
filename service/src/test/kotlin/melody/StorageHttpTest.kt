package melody

import com.auth0.jwt.JWT
import com.auth0.jwt.algorithms.Algorithm
import java.security.KeyPairGenerator
import java.security.interfaces.RSAPublicKey
import java.security.interfaces.RSAPrivateKey
import java.util.*
import java.nio.file.*
import java.nio.file.attribute.PosixFilePermissions
import io.ktor.server.testing.*
import io.ktor.client.request.*
import io.ktor.client.request.forms.*
import io.ktor.client.statement.*
import io.ktor.http.*
import kotlin.test.*
import org.junit.Test
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

class StorageHttpTest {
    @Test fun okHttpProductionMultipartBodyIsReadFullyByKtorRoute() {
        val dir=Files.createTempDirectory("melody-storage-okhttp-http-",PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")))
        try {
            val catalog=FakeCatalog(); val fakeStorage=FakeStorage(); val storage=StorageService(catalog,fakeStorage,dir)
            val keys=KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
            val alg=Algorithm.RSA256(keys.public as RSAPublicKey,keys.private as RSAPrivateKey)
            val token=JWT.create().withIssuer("fixture").withAudience("authenticated").withSubject(catalog.admin.toString()).withExpiresAt(Date(System.currentTimeMillis()+60000)).sign(alg)
            val frame=Fixtures.mp3()
            val audio=ByteArray(frame.size*6400) { frame[it % frame.size] }
            val multipart=MultipartBody.Builder().setType(MultipartBody.FORM)
                .addFormDataPart("metadata","""{"kind":"song","label":"Demo","artist":"${catalog.admin}","duration":500}""")
                .addFormDataPart("file","demo.mp3",audio.toRequestBody("audio/mpeg".toMediaType()))
                .build()
            assertEquals(listOf("metadata","file"),multipart.parts.map { part ->
                Regex("name=\\\"([^\\\"]+)\\\"").find(part.headers?.get("Content-Disposition").orEmpty())?.groupValues?.get(1)
            })
            val port=java.net.ServerSocket(0).use { it.localPort }
            val server=io.ktor.server.engine.embeddedServer(io.ktor.server.netty.Netty,host="127.0.0.1",port=port) {
                recordingModule(verifier("fixture","authenticated",alg),Recorder { _,_,_ -> error("unused") },storage)
            }
            server.start(wait=false)
            try {
                val request=Request.Builder().url("http://127.0.0.1:$port/api/v1/admin/catalog")
                    .header("Authorization","Bearer $token").post(multipart).build()
                OkHttpClient().newCall(request).execute().use { response ->
                    assertEquals(200,response.code,response.body?.string().orEmpty())
                }
                assertContentEquals(audio,fakeStorage.uploadedBytes)
            } finally {
                server.stop(100,1000)
            }
        } finally { Files.walk(dir).use { it.sorted(Comparator.reverseOrder()).forEach(Files::delete) } }
    }

    @Test fun createSongRouteReadsSyntheticAudioBytesBeforeValidation() {
        val dir=Files.createTempDirectory("melody-storage-audio-http-",PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")))
        try {
            val catalog=FakeCatalog(); val storage=FakeStorage(); val service=StorageService(catalog,storage,dir)
            val keys=KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
            val alg=Algorithm.RSA256(keys.public as RSAPublicKey,keys.private as RSAPrivateKey)
            val token=JWT.create().withIssuer("fixture").withAudience("authenticated").withSubject(catalog.admin.toString()).withExpiresAt(Date(System.currentTimeMillis()+60000)).sign(alg)
            val expected=Fixtures.mp3()
            testApplication {
                application { recordingModule(verifier("fixture","authenticated",alg),Recorder { _,_,_ -> error("unused") },service) }
                val response=client.post("/api/v1/admin/catalog") {
                    bearerAuth(token)
                    setBody(MultiPartFormDataContent(formData {
                        append("metadata","""{"kind":"song","label":"Demo","artist":"${catalog.admin}","duration":500}""")
                        append("file",expected,Headers.build {
                            append(HttpHeaders.ContentType,"audio/mpeg")
                            append(HttpHeaders.ContentDisposition,"filename=demo.mp3")
                        })
                    }))
                }
                assertEquals(HttpStatusCode.OK,response.status,response.bodyAsText())
            }
            assertEquals(expected.toList(),storage.uploadedBytes?.toList())
        } finally { Files.walk(dir).use { it.sorted(Comparator.reverseOrder()).forEach(Files::delete) } }
    }

    @Test fun uploadAndRefreshRoutes() {
        val dir=Files.createTempDirectory("melody-storage-http-",PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")))
        try {
            val catalog=FakeCatalog(); val storage=StorageService(catalog,FakeStorage(),dir)
            val keys=KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
            val alg=Algorithm.RSA256(keys.public as RSAPublicKey,keys.private as RSAPrivateKey)
            val token=JWT.create().withIssuer("fixture").withAudience("authenticated").withSubject(catalog.admin.toString()).withExpiresAt(Date(System.currentTimeMillis()+60000)).sign(alg)
            testApplication {
                application { recordingModule(verifier("fixture","authenticated",alg),Recorder { _,_,_ -> error("unused") },storage) }
                val route="/api/v1/admin/catalog"
                assertEquals(401,client.post(route).status.value)
                val created=client.post(route) {
                    bearerAuth(token)
                    setBody(MultiPartFormDataContent(formData {
                        append("metadata","""{"kind":"artist","label":"Demo"}""")
                        append("file",Fixtures.png(),Headers.build {
                            append(HttpHeaders.ContentType,"image/png")
                            append(HttpHeaders.ContentDisposition,"filename=demo.png")
                        })
                    }))
                }
                assertEquals(200,created.status.value,created.bodyAsText())
                assertTrue(created.bodyAsText().contains(catalog.allocated.toString()))
                catalog.path=null
                val id=UUID.randomUUID()
                val unauth=client.post("/api/v1/catalog-files/artwork/$id") { contentType(ContentType.Image.PNG); setBody(Fixtures.png()) }
                assertEquals(HttpStatusCode.Unauthorized,unauth.status)
                val uploaded=client.post("/api/v1/catalog-files/artwork/$id") {
                    bearerAuth(token); header("X-Expected-Path","none"); header("X-File-Name","safe.png"); contentType(ContentType.Image.PNG); setBody(Fixtures.png())
                }
                assertEquals(HttpStatusCode.OK,uploaded.status,uploaded.bodyAsText())
                assertTrue(uploaded.bodyAsText().contains("object_path"))
                val public=client.get("/api/v1/catalog-files/artwork/$id/public-url")
                assertEquals(HttpStatusCode.OK,public.status,public.bodyAsText())
                val playbackOperationId=UUID.randomUUID().toString()
                val refreshed=client.post("/api/v1/songs/$id/audio-url") {
                    bearerAuth(token)
                    header("X-Melody-Playback-Operation-Id",playbackOperationId)
                }
                assertEquals(HttpStatusCode.OK,refreshed.status,refreshed.bodyAsText()); assertTrue(refreshed.bodyAsText().contains("1800"))
                val anonymousRefresh=client.post("/api/v1/songs/$id/audio-url")
                assertEquals(HttpStatusCode.Unauthorized,anonymousRefresh.status)
            }
        } finally { Files.walk(dir).use { it.sorted(Comparator.reverseOrder()).forEach(Files::delete) } }
    }
}
