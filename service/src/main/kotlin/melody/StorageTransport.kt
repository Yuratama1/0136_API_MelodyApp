package melody

import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.time.Duration
import java.nio.file.Path
import java.nio.file.Files
import java.io.RandomAccessFile
import java.util.Base64
import kotlinx.serialization.json.*

class NewObject internal constructor(val kind: MediaKind,id: java.util.UUID,media: ValidMedia) {
    val path = "$id/${java.util.UUID.randomUUID()}.${media.extension}"
}

interface StorageTransport {
    fun upload(kind: MediaKind, path: String, file: Path, media: ValidMedia)
    fun signedAudio(path: String): String
    fun publicUrl(kind: MediaKind,path: String): String
    fun list(kind: MediaKind): List<String>
    fun delete(target: NewObject)
}
class SupabaseStorageTransport(private val base: URI, private val tus: URI, private val key: String, allowLocal: Boolean=false) : StorageTransport {
    private val client=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).followRedirects(HttpClient.Redirect.NEVER).build()
    init { require(listOf(base,tus).all { it.scheme=="https" || allowLocal && it.host in listOf("localhost","127.0.0.1") }); require(base.userInfo==null && tus.userInfo==null) }
    private fun request(uri: URI)=HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(60)).header("apikey",key).header("Authorization","Bearer $key")
    private fun send(builder: HttpRequest.Builder): Pair<Int,String> {
        val r=client.send(builder.build(),HttpResponse.BodyHandlers.ofInputStream())
        val body=r.body().use { String(it.readNBytes(65537),Charsets.UTF_8) }
        if(body.length>65536) throw StorageProblem(502,"storage_response_invalid")
        return r.statusCode() to body
    }
    private fun endpoint(path: String)=URI.create(base.toString().trimEnd('/')+path)
    override fun upload(kind: MediaKind,path: String,file: Path,media: ValidMedia) {
        if(media.size>6_000_000L) resumable(kind,path,file,media) else {
            val (code,_)=send(request(endpoint("/object/${kind.bucket}/$path")).header("Content-Type",media.mime).header("x-upsert","false").header("cache-control","max-age=31536000").POST(HttpRequest.BodyPublishers.ofFile(file)))
            if(code !in 200..299) throw StorageProblem(502,"upload_failed")
        }
    }
    private fun resumable(kind: MediaKind,path: String,file: Path,media: ValidMedia) {
        val metadata=mapOf("bucketName" to kind.bucket,"objectName" to path,"contentType" to media.mime,"cacheControl" to "31536000").entries.joinToString(",") { "${it.key} ${Base64.getEncoder().encodeToString(it.value.toByteArray())}" }
        val created=client.send(request(tus).header("Tus-Resumable","1.0.0").header("Upload-Length",media.size.toString()).header("Upload-Metadata",metadata).header("x-upsert","false").POST(HttpRequest.BodyPublishers.noBody()).build(),HttpResponse.BodyHandlers.discarding())
        if(created.statusCode()!=201) throw StorageProblem(502,"resumable_creation_failed")
        val location=tus.resolve(created.headers().firstValue("Location").orElseThrow())
        if(location.scheme!=tus.scheme || location.authority!=tus.authority || !location.path.startsWith(tus.path.trimEnd('/')+"/")) throw StorageProblem(502,"unsafe_upload_location")
        var offset=0L; var failures=0
        RandomAccessFile(file.toFile(),"r").use { input ->
            while(offset<media.size) {
                try {
                    input.seek(offset); val bytes=ByteArray(minOf(6*MediaValidation.MIB,media.size-offset).toInt()); input.readFully(bytes)
                    val response=client.send(request(location).header("Tus-Resumable","1.0.0").header("Upload-Offset",offset.toString()).header("Content-Type","application/offset+octet-stream").method("PATCH",HttpRequest.BodyPublishers.ofByteArray(bytes)).build(),HttpResponse.BodyHandlers.discarding())
                    if(response.statusCode()!=204) throw java.io.IOException("TUS PATCH failed")
                    val next=response.headers().firstValue("Upload-Offset").orElse("").toLongOrNull()
                    if(next!=offset+bytes.size) throw java.io.IOException("TUS offset mismatch")
                    offset=next; failures=0
                } catch(_: Exception) {
                    if(++failures>3) throw StorageProblem(502,"resumable_upload_failed")
                    val head=client.send(request(location).header("Tus-Resumable","1.0.0").method("HEAD",HttpRequest.BodyPublishers.noBody()).build(),HttpResponse.BodyHandlers.discarding())
                    if(head.statusCode()!=200 && head.statusCode()!=204) throw StorageProblem(502,"resumable_recovery_failed")
                    val resumed=head.headers().firstValue("Upload-Offset").orElse("").toLongOrNull() ?: throw StorageProblem(502,"resumable_recovery_failed")
                    if(resumed !in offset..media.size) throw StorageProblem(502,"resumable_recovery_failed")
                    offset=resumed
                }
            }
        }
    }
    override fun signedAudio(path: String): String {
        val (code,body)=send(request(endpoint("/object/sign/catalog-audio/$path")).header("Content-Type","application/json").POST(HttpRequest.BodyPublishers.ofString("{\"expiresIn\":1800}")))
        if(code !in 200..299) throw StorageProblem(502,"signed_url_failed")
        val value=Json.parseToJsonElement(body).jsonObject["signedURL"]?.jsonPrimitive?.content ?: throw StorageProblem(502,"signed_url_invalid")
        val url=if(value.startsWith("/object/")) endpoint(value) else base.resolve(value)
        if(url.scheme!=base.scheme || url.authority!=base.authority) throw StorageProblem(502,"signed_url_invalid")
        return url.toString()
    }
    override fun publicUrl(kind: MediaKind,path: String): String {
        require(kind!=MediaKind.AUDIO); return endpoint("/object/public/${kind.bucket}/$path").toString()
    }
    override fun list(kind: MediaKind): List<String> {
        fun page(prefix: String): List<JsonObject> {
            val all=mutableListOf<JsonObject>(); var offset=0
            while(true) {
                val payload=buildJsonObject { put("prefix",prefix); put("limit",100); put("offset",offset); putJsonObject("sortBy") { put("column","name"); put("order","asc") } }.toString()
                val (code,body)=send(request(endpoint("/object/list/${kind.bucket}")).header("Content-Type","application/json").POST(HttpRequest.BodyPublishers.ofString(payload)))
                if(code !in 200..299) throw StorageProblem(502,"object_listing_failed")
                val rows=Json.parseToJsonElement(body).jsonArray.map { it.jsonObject }; all+=rows
                if(all.size>10000) throw StorageProblem(503,"listing_limit_reached")
                if(rows.size<100) break; offset+=100
            }; return all
        }
        val result=mutableListOf<String>()
        val pending=java.util.ArrayDeque<Pair<String,Int>>().apply { add("" to 0) }
        var scanned=0
        while(pending.isNotEmpty()) {
            val (prefix,depth)=pending.removeFirst()
            if(depth>16) throw StorageProblem(503,"listing_depth_limit_reached")
            for(row in page(prefix)) {
                if(++scanned>10000) throw StorageProblem(503,"listing_limit_reached")
                val name=row["name"]?.jsonPrimitive?.content ?: continue
                val path=if(prefix.isEmpty()) name else "$prefix/$name"
                if(row["id"]!=null && row["id"]!=JsonNull) result+=path else pending.add(path to depth+1)
            }
        }
        return result
    }
    override fun delete(target: NewObject) {
        val (code,_)=send(request(endpoint("/object/${target.kind.bucket}/${target.path}")).DELETE())
        if(code !in 200..299) throw StorageProblem(502,"storage_cleanup_failed")
    }
}
