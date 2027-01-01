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

class StorageHttpTest {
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
                val refreshed=client.post("/api/v1/songs/$id/audio-url") { bearerAuth(token) }
                assertEquals(HttpStatusCode.OK,refreshed.status,refreshed.bodyAsText()); assertTrue(refreshed.bodyAsText().contains("1800"))
                val anonymousRefresh=client.post("/api/v1/songs/$id/audio-url")
                assertEquals(HttpStatusCode.Unauthorized,anonymousRefresh.status)
            }
        } finally { Files.walk(dir).use { it.sorted(Comparator.reverseOrder()).forEach(Files::delete) } }
    }
}
