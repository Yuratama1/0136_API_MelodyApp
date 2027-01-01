package melody

import io.ktor.http.content.*
import io.ktor.utils.io.jvm.javaio.toInputStream
import java.nio.file.*
import java.nio.file.attribute.PosixFilePermissions
import java.sql.DriverManager
import java.util.UUID
import java.util.concurrent.Semaphore
import java.io.InputStream
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import org.slf4j.LoggerFactory

interface CatalogFiles {
    fun allocate(): UUID
    fun insert(user: UUID,id: UUID,metadata: Metadata,path: String?)
    fun requireUser(user: UUID)
    fun requireAdmin(user: UUID)
    fun reference(kind: MediaKind,id: UUID): String?
    fun replace(user: UUID,kind: MediaKind,id: UUID,expected: String?,path: String)
    fun references(kind: MediaKind): Set<String>
}
class JdbcCatalogFiles(
    private val url: String,
    private val password: String,
    private val username: String = "melody_storage_login",
) : CatalogFiles {
    private fun connection()=DriverManager.getConnection(url,username,password)
    override fun allocate() = connection().use { c ->
        c.createStatement().use { it.executeQuery("select gen_random_uuid()").use { r ->
            check(r.next())
            r.getObject(1,UUID::class.java)
        } }
    }
    override fun insert(user: UUID,id: UUID,metadata: Metadata,path: String?) {
        val c = connection()
        try { c.insertCatalog(user,id,metadata,path) } finally { runCatching { c.close() } }
    }
    override fun requireUser(user: UUID) { connection().use { c -> c.prepareStatement("select id from public.users where id=?").use { s -> s.setObject(1,user); s.executeQuery().use { if(!it.next()) throw StorageProblem(401,"unauthorized") } } } }
    override fun requireAdmin(user: UUID) { connection().use { c -> c.prepareStatement("select role from public.users where id=?").use { s -> s.setObject(1,user); s.executeQuery().use { if(!it.next() || it.getString(1)!="admin") throw StorageProblem(403,"admin_required") } } } }
    override fun reference(kind: MediaKind,id: UUID): String? = connection().use { c -> c.prepareStatement("select ${kind.column} from public.${kind.table} where id=?").use { s -> s.setObject(1,id); s.executeQuery().use { if(!it.next()) throw StorageProblem(404,"catalog_record_not_found"); it.getString(1) } } }
    override fun replace(user: UUID,kind: MediaKind,id: UUID,expected: String?,path: String) { connection().use { c ->
        c.autoCommit=false
        try {
            c.prepareStatement("select role from public.users where id=?").use { s -> s.setObject(1,user); s.executeQuery().use { if(!it.next() || it.getString(1)!="admin") throw StorageProblem(403,"admin_required") } }
            c.prepareStatement("update public.${kind.table} set ${kind.column}=? where id=? and ${kind.column} is not distinct from ?").use { s -> s.setString(1,path); s.setObject(2,id); s.setString(3,expected); if(s.executeUpdate()!=1) throw StorageProblem(409,"reference_conflict") }
            c.commit()
        } catch(e: Exception) { c.rollback(); throw e }
    } }
    override fun references(kind: MediaKind): Set<String> = connection().use { c -> c.createStatement().use { s -> s.executeQuery("select ${kind.column} from public.${kind.table} where ${kind.column} is not null").use { r -> buildSet { while(r.next()) add(r.getString(1)) } } } }
}
@Serializable data class UploadedFile(val operation_id: String,val bucket: String,val object_path: String,val previous_path: String?)
@Serializable data class FileUrl(val url: String,val expires_in: Int?=null)
@Serializable data class OrphanCandidates(val bucket: String,val candidates: List<String>,val deletion_performed: Boolean=false)
class StorageService(val catalog: CatalogFiles,private val transport: StorageTransport,private val work: Path) {
    private val log = LoggerFactory.getLogger("melody.storage")
    private val slots=Semaphore(2)
    init {
        if(!Files.exists(work)) Files.createDirectories(work,PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")))
        require(!Files.isSymbolicLink(work) && Files.isDirectory(work))
        require(Files.getPosixFilePermissions(work).none { it.name.startsWith("GROUP") || it.name.startsWith("OTHERS") }) { "Storage work directory must be private" }
    }
    private fun journal(op: UUID,kind: MediaKind,id: UUID,path: String,state: String) {
        val json=buildJsonObject { put("operation_id",op.toString()); put("kind",kind.name); put("catalog_id",id.toString()); put("object_path",path); put("state",state) }.toString()
        val file=work.resolve("$op-$state.json")
        Files.writeString(file,json,StandardOpenOption.CREATE_NEW)
        Files.setPosixFilePermissions(file,PosixFilePermissions.fromString("rw-------"))
    }
    fun upload(user: UUID,kind: MediaKind,id: UUID,expected: String?,mime: String,name: String,input: InputStream): UploadedFile {
        catalog.requireAdmin(user)
        if(!slots.tryAcquire()) throw StorageProblem(429,"upload_capacity_reached")
        var temp: Path?=null
        try {
            if(catalog.reference(kind,id)!=expected) throw StorageProblem(409,"reference_conflict")
            val max=MediaValidation.limit(kind,mime)
            temp=Files.createTempFile(work,"validation-",".tmp",PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-------")))
            var size=0L
            Files.newOutputStream(temp).use { output ->
                val buf=ByteArray(65536)
                while(true) { val n=input.read(buf); if(n<0) break; size+=n; if(size>max) throw StorageProblem(413,"file_too_large"); output.write(buf,0,n) }
            }
            val media=MediaValidation.validate(temp,kind,mime,name)
            val operation=UUID.randomUUID(); val path="$id/${UUID.randomUUID()}.${media.extension}"
            journal(operation,kind,id,path,"pending")
            try { transport.upload(kind,path,temp,media) } catch(_: Exception) {
                journal(operation,kind,id,path,"upload_uncertain"); throw StorageProblem(502,"upload_failed_recovery_required")
            }
            journal(operation,kind,id,path,"uploaded")
            try { catalog.replace(user,kind,id,expected,path) } catch(e: Exception) {
                journal(operation,kind,id,path,"reference_uncertain")
                if(e is StorageProblem) throw e
                throw StorageProblem(503,"reference_update_failed_recovery_required")
            }
            journal(operation,kind,id,path,"attached")
            return UploadedFile(operation.toString(),kind.bucket,path,expected)
        } finally { if(temp!=null) Files.deleteIfExists(temp); slots.release() }
    }
    suspend fun create(user: UUID, parts: io.ktor.http.content.MultiPartData): Created {
        catalog.requireAdmin(user)
        if (!slots.tryAcquire()) throw StorageProblem(429,"upload_capacity_reached")
        var file: Path? = null
        var metadata: Metadata? = null
        var media: ValidMedia? = null
        try {
            while (true) {
                val part = parts.readPart() ?: break
                try {
                    when (part) {
                        is PartData.FormItem -> {
                            require(part.name=="metadata" && metadata==null)
                            require(part.value.toByteArray(Charsets.UTF_8).size <= 65536)
                            metadata=Json.decodeFromString<Metadata>(part.value)
                        }
                        is PartData.FileItem -> {
                            require(part.name=="file" && file==null)
                            val kind = requireNotNull(requireNotNull(metadata).validate(true))
                            val mime = requireNotNull(part.contentType).withoutParameters().toString()
                            val limit = MediaValidation.limit(kind,mime)
                            val temp = Files.createTempFile(work,"create-",".tmp")
                            file=temp
                            part.provider().toInputStream().use { input ->
                                Files.newOutputStream(temp).use { out ->
                                    val buffer=ByteArray(65536)
                                    var total=0L
                                    while(true) {
                                        val n=input.read(buffer)
                                        if(n<0) break
                                        total+=n
                                        if(total>limit) throw StorageProblem(413,"file_too_large")
                                        out.write(buffer,0,n)
                                    }
                            log.info("storage_file_part_bytes kind={} bytes={}",kind,total)
                                }
                            }
                            media=MediaValidation.validate(temp,kind,mime,part.originalFileName.orEmpty())
                        }
                        else -> throw IllegalArgumentException()
                    }
                } finally { part.dispose() }
            }
            return persistNew(user,requireNotNull(metadata),file,media)
        } finally {
            slots.release()
            file?.let { Files.deleteIfExists(it) }
        }
    }

    internal fun persistNew(user: UUID,m: Metadata,file: Path?,media: ValidMedia?): Created {
        catalog.requireAdmin(user)
        val kind=m.validate(file!=null)
        val id=catalog.allocate()
        if(file==null) {
            catalog.insert(user,id,m,null)
            return Created(id.toString(),null)
        }
        requireNotNull(kind)
        requireNotNull(media)
        val op=UUID.randomUUID()
        val target=NewObject(kind,id,media)
        val path=target.path
        journal(op,kind,id,path,"pending")
        try { transport.upload(kind,path,file,media) } catch (_: Exception) {
            journal(op,kind,id,path,"upload_uncertain")
            throw StorageProblem(502,"upload_failed_recovery_required")
        }
        try {
            journal(op,kind,id,path,"uploaded")
            catalog.insert(user,id,m,path)
        } catch (_: UnknownCommit) {
            journal(op,kind,id,path,"commit_unknown")
            throw StorageProblem(503,"commit_unknown_check_catalog")
        } catch (failure: Exception) {
            try { transport.delete(target) } catch (_: Exception) {
                journal(op,kind,id,path,"orphan")
                throw StorageProblem(502,"orphan_cleanup_failed")
            }
            journal(op,kind,id,path,"compensated")
            throw failure
        }
        journal(op,kind,id,path,"attached")
        return Created(id.toString(),path)
    }

    private fun safeReference(path: String?): String {
        if(path==null) throw StorageProblem(404,"file_not_found")
        if(path.length>256 || !path.matches(Regex("[A-Za-z0-9_/-]+\\.[a-zA-Z0-9]+")) || path.contains("..") || path.startsWith("/")) throw StorageProblem(409,"unsafe_stored_path")
        return path
    }
    fun audioUrl(user: UUID,id: UUID,operationId: String = UUID.randomUUID().toString()): FileUrl {
        val operation = operationId
        fun logStage(stage: String, startedAt: Long, result: String) {
            log.info("playback_route_stage operation_id={} stage={} duration_ms={} result={}",
                operation, stage, (System.nanoTime() - startedAt) / 1_000_000, result)
        }
        val authStart = System.nanoTime()
        try {
            catalog.requireUser(user)
            logStage("user_authorization", authStart, "success")
        } catch (failure: Exception) {
            logStage("user_authorization", authStart, "failed")
            throw failure
        }
        val referenceStart = System.nanoTime()
        val path = try {
            safeReference(catalog.reference(MediaKind.AUDIO, id)).also {
                logStage("audio_reference_lookup", referenceStart, "success")
            }
        } catch (failure: Exception) {
            logStage("audio_reference_lookup", referenceStart, "failed")
            throw failure
        }
        val signedStart = System.nanoTime()
        return try {
            FileUrl(transport.signedAudio(path), 1800).also {
                logStage("signed_url_request", signedStart, "success")
            }
        } catch (failure: Exception) {
            logStage("signed_url_request", signedStart, "failed")
            throw failure
        }
    }
    fun artworkUrl(kind: MediaKind,id: UUID): FileUrl { if(kind==MediaKind.AUDIO) throw StorageProblem(400,"invalid_kind"); return FileUrl(transport.publicUrl(kind,safeReference(catalog.reference(kind,id)))) }
    fun orphans(user: UUID,kind: MediaKind): OrphanCandidates {
        catalog.requireAdmin(user); val refs=catalog.references(kind)
        return OrphanCandidates(kind.bucket,transport.list(kind).filter { it !in refs })
    }
}
