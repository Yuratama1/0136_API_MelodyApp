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
import java.security.KeyFactory
import java.security.interfaces.RSAPublicKey
import java.security.interfaces.ECPublicKey
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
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
class JdbcRecorder(private val url: String, private val password: String) : Recorder {
    override fun record(user: UUID, song: UUID, session: UUID): RecordingResponse {
        try {
            DriverManager.getConnection(url, "melody_ktor_login", password).use { c ->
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
    val algorithmName = env("JWT_ALGORITHM")
    val bytes = Base64.getDecoder().decode(env("JWT_PUBLIC_KEY_PEM").replace("-----BEGIN PUBLIC KEY-----", "").replace("-----END PUBLIC KEY-----", "").replace(Regex("\\s"), ""))
    val algorithm = when (algorithmName) {
        "RS256" -> Algorithm.RSA256(KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(bytes)) as RSAPublicKey, null)
        "ES256" -> Algorithm.ECDSA256(KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(bytes)) as ECPublicKey, null)
        else -> error("Unsupported JWT_ALGORITHM; configure RS256 or ES256")
    }
    val verifier = verifier(env("JWT_ISSUER"), env("JWT_AUDIENCE"), algorithm)
    require(env("DB_USERNAME") == "melody_ktor_login")
    val recorder = JdbcRecorder(env("DB_URL"), env("DB_PASSWORD"))
    val storage = if (System.getenv("STORAGE_ENABLED") == "true") {
        require(env("STORAGE_DB_USERNAME") == "melody_storage_login")
        StorageService(JdbcCatalogFiles(env("STORAGE_DB_URL"),env("STORAGE_DB_PASSWORD")),
            SupabaseStorageTransport(java.net.URI(env("STORAGE_API_URL")),java.net.URI(env("STORAGE_TUS_URL")),env("STORAGE_SERVICE_ROLE_KEY")),
            java.nio.file.Path.of(env("STORAGE_WORK_DIR")))
    } else null
    embeddedServer(Netty, host = "127.0.0.1", port = System.getenv("PORT")?.toInt() ?: 8080) { recordingModule(verifier, recorder, storage) }.start(wait=true)
}
