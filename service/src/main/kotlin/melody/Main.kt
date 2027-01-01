package melody

import com.auth0.jwt.JWT
import com.auth0.jwt.algorithms.Algorithm
import com.auth0.jwt.interfaces.JWTVerifier
import io.ktor.http.*
import io.ktor.server.application.*
import io.ktor.server.engine.*
import io.ktor.server.netty.*
import io.ktor.server.plugins.contentnegotiation.*
import io.ktor.server.plugins.statuspages.*
import io.ktor.serialization.kotlinx.json.*
import io.ktor.server.request.*
import io.ktor.server.response.*
import io.ktor.server.routing.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import java.time.Duration
import java.util.Base64
import kotlinx.serialization.SerialName
import java.util.UUID
import java.sql.DriverManager
import java.sql.SQLException

@Serializable data class RecordingRequest(val song_id: String, val session_id: String)
@Serializable data class RecordingResponse(val id: String, val user_id: String, val song_id: String, val session_id: String, val played_at: String, val created: Boolean)
@Serializable data class ApiError(val error: String)
class SessionConflict : Exception()
fun uuid(value: String): UUID {
    require(value.matches(Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")))
    return UUID.fromString(value)
}
fun interface Recorder { fun record(user: UUID, song: UUID, session: UUID): RecordingResponse }
class JdbcRecorder(private val url: String, private val password: String, private val username: String = "melody_ktor_login") : Recorder {
    override fun record(user: UUID, song: UUID, session: UUID): RecordingResponse {
        try {
            DriverManager.getConnection(url, username, password).use { c ->
                c.prepareStatement("select * from melody_private.record_play_history_result(?, ?, ?)").use { s ->
                    s.queryTimeout = 10
                    s.setObject(1,user); s.setObject(2,song); s.setObject(3,session)
                    s.executeQuery().use { r ->
                        check(r.next())
                        return RecordingResponse(r.getString("id"),r.getString("user_id"),r.getString("song_id"),r.getString("session_id"),r.getTimestamp("played_at").toInstant().toString(),r.getBoolean("created"))
                    }
                }
            }
        } catch (e: SQLException) {
            if (e.sqlState == "P0001") throw SessionConflict()
            throw e
        }
    }
}
fun verifier(issuer: String, audience: String, algorithm: Algorithm): JWTVerifier =
    JWT.require(algorithm).withIssuer(issuer).withAudience(audience).withClaimPresence("exp").withClaimPresence("sub").build()

@Serializable private data class JwksDocument(val keys: List<JwksKey>)
@Serializable private data class JwksKey(val kid: String, val kty: String, val alg: String? = null,
    val crv: String? = null, val x: String, val y: String, @SerialName("use") val use: String? = null)

fun loadEs256Verifier(jwksUrl: String, keyId: String, issuer: String, audience: String): JWTVerifier {
    require(keyId.isNotBlank()) { "JWT_KEY_ID must not be blank" }
    val uri = URI(jwksUrl)
    require(uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null &&
        uri.query == null && uri.fragment == null) { "JWT_JWKS_URL must be a valid HTTPS URL" }
    val client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build()
    val request = HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(10))
        .header("Accept", "application/json").GET().build()
    val response = client.send(request, HttpResponse.BodyHandlers.ofString())
    require(response.statusCode() == 200 && response.body().length <= 1_000_000) {
        "Unable to load JWT JWKS"
    }
    val keys = kotlinx.serialization.json.Json { ignoreUnknownKeys = true }
        .decodeFromString<JwksDocument>(response.body()).keys.filter { it.kid == keyId }
    require(keys.size == 1) { "JWT key ID is missing or ambiguous in JWKS" }
    val jwk = keys.single()
    require(jwk.kty == "EC" && jwk.crv == "P-256" &&
        (jwk.alg == null || jwk.alg == "ES256") && (jwk.use == null || jwk.use == "sig")) {
        "JWT JWKS key is not a valid ES256 signing key"
    }
    val params = AlgorithmParameters.getInstance("EC").apply {
        init(ECGenParameterSpec("secp256r1"))
    }.getParameterSpec(ECParameterSpec::class.java)
    fun coordinate(encoded: String): java.math.BigInteger {
        val bytes = Base64.getUrlDecoder().decode(encoded)
        require(bytes.size == 32) { "Invalid P-256 coordinate length" }
        return java.math.BigInteger(1, bytes)
    }
    val key = KeyFactory.getInstance("EC").generatePublic(
        ECPublicKeySpec(ECPoint(coordinate(jwk.x), coordinate(jwk.y)), params),
    ) as ECPublicKey
    require(key.params.curve.field.fieldSize == 256) { "Invalid EC key size" }
    return verifier(issuer, audience, Algorithm.ECDSA256(key, null))
}

fun Application.recordingModule(verifier: JWTVerifier, recorder: Recorder, storage: StorageService? = null) {
    install(ContentNegotiation) { json(kotlinx.serialization.json.Json { ignoreUnknownKeys = false }) }
    install(StatusPages) { exception<Throwable> { call, _ -> call.respond(HttpStatusCode.ServiceUnavailable, ApiError("service_unavailable")) } }
    routing {
        if (storage != null) storageRoutes(verifier,storage)
        get("/health") { call.respondText("ok") }
        post("/api/v1/play-history") {
            val authorization = call.request.headers[HttpHeaders.Authorization]
            val user = try {
                require(authorization != null && authorization.startsWith("Bearer ") && authorization.length < 16384)
                uuid(verifier.verify(authorization.removePrefix("Bearer ")).subject)
            } catch (_: Exception) {
                call.respond(HttpStatusCode.Unauthorized, ApiError("unauthorized")); return@post
            }
            val input = try { call.receive<RecordingRequest>() } catch (_: Exception) {
                call.respond(HttpStatusCode.BadRequest, ApiError("invalid_request")); return@post
            }
            val ids = try { uuid(input.song_id) to uuid(input.session_id) } catch (_: Exception) {
                call.respond(HttpStatusCode.BadRequest, ApiError("invalid_uuid")); return@post
            }
            try {
                val result = withContext(Dispatchers.IO) { recorder.record(user, ids.first, ids.second) }
                call.respond(if (result.created) HttpStatusCode.Created else HttpStatusCode.OK, result)
            } catch (_: SessionConflict) { call.respond(HttpStatusCode.Conflict, ApiError("session_conflict"))
            } catch (_: Exception) { call.respond(HttpStatusCode.ServiceUnavailable, ApiError("recording_unavailable")) }
        }
    }
}
fun main() {
    fun env(name: String) = requireNotNull(System.getenv(name)) { "Missing configuration: $name" }
    require(env("JWT_ALGORITHM") == "ES256") { "JWT_ALGORITHM must be ES256" }
    val verifier = loadEs256Verifier(env("JWT_JWKS_URL"), env("JWT_KEY_ID"),
        env("JWT_ISSUER"), env("JWT_AUDIENCE"))
    val dbUsername = env("DB_USERNAME")
    require(dbUsername == "melody_ktor_login" || dbUsername.matches(Regex("melody_ktor_login\\.[a-z0-9]+"))) {
        "DB_USERNAME must be the Ktor role or its Supavisor username"
    }
    val recorder = JdbcRecorder(env("DB_URL"), env("DB_PASSWORD"), dbUsername)
    val storage = if (System.getenv("STORAGE_ENABLED") == "true") {
        val storageDbUsername = env("STORAGE_DB_USERNAME")
        require(storageDbUsername == "melody_storage_login" || storageDbUsername.matches(Regex("melody_storage_login\\.[a-z0-9]+"))) {
            "STORAGE_DB_USERNAME must be the Storage role or its Supavisor username"
        }
        StorageService(JdbcCatalogFiles(env("STORAGE_DB_URL"),env("STORAGE_DB_PASSWORD"),storageDbUsername),
            SupabaseStorageTransport(java.net.URI(env("STORAGE_API_URL")),java.net.URI(env("STORAGE_TUS_URL")),env("STORAGE_SERVICE_ROLE_KEY")),
            java.nio.file.Path.of(env("STORAGE_WORK_DIR")))
    } else null
    embeddedServer(Netty, host = "127.0.0.1", port = System.getenv("PORT")?.toInt() ?: 8080) { recordingModule(verifier, recorder, storage) }.start(wait=true)
}
