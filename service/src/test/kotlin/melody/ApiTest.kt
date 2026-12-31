package melody

import com.auth0.jwt.JWT
import com.auth0.jwt.algorithms.Algorithm
import io.ktor.server.testing.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import java.security.KeyPairGenerator
import java.security.interfaces.RSAPublicKey
import java.security.interfaces.RSAPrivateKey
import java.time.Instant
import java.util.Date
import java.util.UUID
import kotlin.test.*

class ApiTest {
    private val keys = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
    private val algorithm = Algorithm.RSA256(keys.public as RSAPublicKey, keys.private as RSAPrivateKey)
    private val user = UUID.randomUUID()
    private val song = UUID.randomUUID()
    private val session = UUID.randomUUID()
    private fun token(issuer: String="fixture", audience: String="authenticated", subject: String=user.toString(), expired: Boolean=false, alg: Algorithm=algorithm) =
        JWT.create().withIssuer(issuer).withAudience(audience).withSubject(subject).withExpiresAt(Date.from(Instant.now().plusSeconds(if(expired) -60 else 600))).sign(alg)
    private val body get() = """{"song_id":"$song","session_id":"$session"}"""
    private fun checkApi(expected: HttpStatusCode, auth: String?=token(), payload: String=body, recorder: Recorder=Recorder { u,s,x -> RecordingResponse(UUID.randomUUID().toString(),u.toString(),s.toString(),x.toString(),Instant.now().toString(),true) }) = testApplication {
        application { recordingModule(verifier("fixture","authenticated",algorithm),recorder) }
        val response=client.post("/api/v1/play-history") {
            if(auth!=null) header(HttpHeaders.Authorization,"Bearer $auth")
            contentType(ContentType.Application.Json); setBody(payload)
        }
        assertEquals(expected,response.status)
    }
    @Test fun health() = testApplication {
        application { recordingModule(verifier("fixture","authenticated",algorithm),Recorder { _,_,_ -> error("unused") }) }
        assertEquals("ok",client.get("/health").bodyAsText())
    }
    @Test fun missingAuthorization()=checkApi(HttpStatusCode.Unauthorized,auth=null)
    @Test fun malformedToken()=checkApi(HttpStatusCode.Unauthorized,auth="bad")
    @Test fun wrongSignature() {
        val other=KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
        checkApi(HttpStatusCode.Unauthorized,auth=token(alg=Algorithm.RSA256(other.public as RSAPublicKey,other.private as RSAPrivateKey)))
    }
    @Test fun wrongAlgorithm()=checkApi(HttpStatusCode.Unauthorized,auth=token(alg=Algorithm.HMAC256("fixture-only")))
    @Test fun expired()=checkApi(HttpStatusCode.Unauthorized,auth=token(expired=true))
    @Test fun wrongIssuer()=checkApi(HttpStatusCode.Unauthorized,auth=token(issuer="wrong"))
    @Test fun wrongAudience()=checkApi(HttpStatusCode.Unauthorized,auth=token(audience="wrong"))
    @Test fun wrongSubject()=checkApi(HttpStatusCode.Unauthorized,auth=token(subject="bad"))
    @Test fun missingExpiry()=checkApi(HttpStatusCode.Unauthorized,auth=JWT.create().withIssuer("fixture").withAudience("authenticated").withSubject(user.toString()).sign(algorithm))
    @Test fun malformedJson()=checkApi(HttpStatusCode.BadRequest,payload="{")
    @Test fun invalidUuid()=checkApi(HttpStatusCode.BadRequest,payload="""{"song_id":"bad","session_id":"$session"}""")
    @Test fun clientIdentityRejected()=checkApi(HttpStatusCode.BadRequest,payload=body.dropLast(1)+",\"user_id\":\"${UUID.randomUUID()}\"}")
    @Test fun successfulVerifiedIdentity()=checkApi(HttpStatusCode.Created,recorder=Recorder { u,s,x ->
        assertEquals(user,u); assertEquals(song,s); assertEquals(session,x)
        RecordingResponse(UUID.randomUUID().toString(),u.toString(),s.toString(),x.toString(),Instant.now().toString(),true)
    })
    @Test fun retry()=checkApi(HttpStatusCode.OK,recorder=Recorder { u,s,x -> RecordingResponse(UUID.randomUUID().toString(),u.toString(),s.toString(),x.toString(),Instant.now().toString(),false) })
    @Test fun conflict()=checkApi(HttpStatusCode.Conflict,recorder=Recorder { _,_,_ -> throw SessionConflict() })
    @Test fun databaseFailure()=checkApi(HttpStatusCode.ServiceUnavailable,recorder=Recorder { _,_,_ -> throw java.sql.SQLException("secret detail") })
}

class JdbcIntegrationTest {
    @Test fun disposableDatabaseRecording() {
        org.junit.Assume.assumeTrue("Disposable JDBC target not supplied", System.getenv("MELODY_TEST_DB_URL") != null)
        val url=System.getenv("MELODY_TEST_DB_URL")!!
        val recorder=JdbcRecorder(url,"")
        val user=UUID.fromString("f0000000-0000-0000-0000-000000000001")
        val song=UUID.fromString("f2000000-0000-0000-0000-000000000001")
        val session=UUID.randomUUID()
        val first=recorder.record(user,song,session)
        assertTrue(first.created)
        val retry=recorder.record(user,song,session)
        assertFalse(retry.created); assertEquals(first.id,retry.id)
        assertFailsWith<SessionConflict> { recorder.record(UUID.randomUUID(),song,session) }
        val keys=KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
        val alg=Algorithm.RSA256(keys.public as RSAPublicKey,keys.private as RSAPrivateKey)
        val jwt=JWT.create().withIssuer("fixture").withAudience("authenticated").withSubject(user.toString()).withExpiresAt(Date.from(Instant.now().plusSeconds(600))).sign(alg)
        testApplication {
            application { recordingModule(verifier("fixture","authenticated",alg),recorder) }
            val result=client.post("/api/v1/play-history") {
                header(HttpHeaders.Authorization,"Bearer $jwt")
                contentType(ContentType.Application.Json)
                setBody("""{"song_id":"$song","session_id":"$session"}""")
            }
            assertEquals(HttpStatusCode.OK,result.status)
            assertTrue(result.bodyAsText().contains(first.id))
        }

    }
}
