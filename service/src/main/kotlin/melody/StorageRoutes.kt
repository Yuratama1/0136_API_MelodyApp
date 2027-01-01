package melody

import com.auth0.jwt.interfaces.JWTVerifier
import io.ktor.server.application.*
import io.ktor.server.routing.*
import io.ktor.server.request.*
import io.ktor.server.response.*
import io.ktor.http.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

fun Route.storageRoutes(verifier: JWTVerifier,service: StorageService) {
    fun identity(call: ApplicationCall): UUID {
        val h=call.request.headers[HttpHeaders.Authorization]
        try { require(h!=null && h.startsWith("Bearer ") && h.length<16384); return uuid(verifier.verify(h.removePrefix("Bearer ")).subject) }
        catch(_: Exception) { throw StorageProblem(401,"unauthorized") }
    }
    fun playbackOperationId(call: ApplicationCall): String = call.request.headers["X-Melody-Playback-Operation-Id"]
        ?.let { raw -> runCatching { UUID.fromString(raw).toString() }.getOrNull() }
        ?: "unavailable"
    suspend fun respond(call: ApplicationCall,operation: suspend ()->Any) {
        try { val result=operation(); call.response.header(HttpHeaders.CacheControl,"no-store"); call.respond(result) }
        catch(e: StorageProblem) {
            call.application.log.info("storage_route_failure operation_id={} status={} code={}",playbackOperationId(call),e.status,e.code)
            call.respond(HttpStatusCode.fromValue(e.status),ApiError(e.code))
        }
        catch(_: IllegalArgumentException) { call.respond(HttpStatusCode.BadRequest,ApiError("invalid_request")) }
        catch(e: Exception) {
            call.application.log.info("storage_route_failure operation_id={} status=503 code=storage_unavailable exception={}",playbackOperationId(call),e.javaClass.simpleName)
            call.respond(HttpStatusCode.ServiceUnavailable,ApiError("storage_unavailable"))
        }
    }
    post("/api/v1/admin/catalog") {
        respond(call) {
            val user = identity(call)
            withContext(Dispatchers.IO) { service.catalog.requireAdmin(user) }
            // Ktor applies this limit to file parts too; media-specific limits remain in StorageService.
            val parts = call.receiveMultipart(formFieldLimit = 50L * 1024 * 1024)
            withContext(Dispatchers.IO) { service.create(user, parts) }
        }
    }
    post("/api/v1/catalog-files/{kind}/{id}") {
        respond(call) {
            val user=identity(call)
            val kind=MediaKind.parse(call.parameters["kind"]!!); val id=uuid(call.parameters["id"]!!)
            val expected=call.request.headers["X-Expected-Path"] ?: throw StorageProblem(428,"expected_path_required")
            val filename=call.request.headers["X-File-Name"] ?: throw StorageProblem(400,"filename_required")
            val mime=call.request.contentType().withoutParameters().toString()
            // Authorize before consuming the bounded request stream.
            withContext(Dispatchers.IO) { service.catalog.requireAdmin(user) }
            val input=call.receiveStream()
            withContext(Dispatchers.IO) { input.use { service.upload(user,kind,id,expected.takeUnless { it=="none" },mime,filename,it) } }
        }
    }
    post("/api/v1/songs/{id}/audio-url") { respond(call) {
        val user=identity(call)
        val id=uuid(call.parameters["id"]!!)
        val operationId=playbackOperationId(call).takeUnless { it=="unavailable" } ?: UUID.randomUUID().toString()
        withContext(Dispatchers.IO) { service.audioUrl(user,id,operationId) }.also { result ->
            call.application.log.info("playback_route_complete operation_id={} status=200 code=ok expires_in={}",operationId,result.expires_in)
        }
    } }
    get("/api/v1/catalog-files/{kind}/{id}/public-url") { respond(call) { val kind=MediaKind.parse(call.parameters["kind"]!!); val id=uuid(call.parameters["id"]!!); withContext(Dispatchers.IO) { service.artworkUrl(kind,id) } } }
    get("/api/v1/storage/orphan-candidates/{kind}") { respond(call) { val user=identity(call); val kind=MediaKind.parse(call.parameters["kind"]!!); withContext(Dispatchers.IO) { service.orphans(user,kind) } } }
}
