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
import java.sql.SQLException

fun Route.storageRoutes(verifier: JWTVerifier,service: StorageService) {
    fun identity(call: ApplicationCall): UUID {
        val h=call.request.headers[HttpHeaders.Authorization]
        try { require(h!=null && h.startsWith("Bearer ") && h.length<16384); return uuid(verifier.verify(h.removePrefix("Bearer ")).subject) }
        catch(_: Exception) { throw StorageProblem(401,"unauthorized") }
    }
    suspend fun respond(call: ApplicationCall,event: String,operation: suspend ()->Any) {
        try {
            val result=operation()
            call.response.header(HttpHeaders.CacheControl,"no-store")
            call.respond(result)
            call.application.environment.log.info("storage_route_success operation=$event status=200")
        } catch(e: StorageProblem) {
            call.application.environment.log.warn("storage_route_failure operation=$event status=${e.status} code=${e.code}")
            call.respond(HttpStatusCode.fromValue(e.status),ApiError(e.code))
        } catch(e: IllegalArgumentException) {
            call.application.environment.log.warn("storage_route_failure operation=$event status=400 code=invalid_request exception=${e.javaClass.simpleName}")
            call.respond(HttpStatusCode.BadRequest,ApiError("invalid_request"))
        } catch(e: Exception) {
            val sql = e as? SQLException
            val sqlState = sql?.sqlState ?: "none"
            call.application.environment.log.error("storage_route_failure operation=$event status=503 code=storage_unavailable exception=${e.javaClass.simpleName} sql_state=$sqlState")
            call.respond(HttpStatusCode.ServiceUnavailable,ApiError("storage_unavailable"))
        }
    }
    post("/api/v1/admin/catalog") {
        respond(call,"admin_catalog_create") {
            call.application.environment.log.info("storage_route_stage operation=admin_catalog_create stage=token_verification")
            val user = identity(call)
            call.application.environment.log.info("storage_route_stage operation=admin_catalog_create stage=admin_database_check")
            withContext(Dispatchers.IO) { service.catalog.requireAdmin(user) }
            call.application.environment.log.info("storage_route_stage operation=admin_catalog_create stage=multipart_receive")
            val parts = call.receiveMultipart(formFieldLimit = 65536L)
            call.application.environment.log.info("storage_route_stage operation=admin_catalog_create stage=service_create")
            withContext(Dispatchers.IO) { service.create(user, parts) }
        }
    }
    post("/api/v1/catalog-files/{kind}/{id}") {
        respond(call,"catalog_file_upload") {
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
    post("/api/v1/songs/{id}/audio-url") { respond(call,"song_audio_url") { val user=identity(call); val id=uuid(call.parameters["id"]!!); withContext(Dispatchers.IO) { service.audioUrl(user,id) } } }
    get("/api/v1/catalog-files/{kind}/{id}/public-url") { respond(call,"catalog_file_public_url") { val kind=MediaKind.parse(call.parameters["kind"]!!); val id=uuid(call.parameters["id"]!!); withContext(Dispatchers.IO) { service.artworkUrl(kind,id) } } }
    get("/api/v1/storage/orphan-candidates/{kind}") { respond(call,"storage_orphan_candidates") { val user=identity(call); val kind=MediaKind.parse(call.parameters["kind"]!!); withContext(Dispatchers.IO) { service.orphans(user,kind) } } }
}
