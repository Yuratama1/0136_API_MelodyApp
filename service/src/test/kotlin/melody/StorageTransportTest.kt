package melody

import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import java.net.URI
import java.nio.file.Files
import kotlin.test.*
import org.junit.Test

class StorageTransportTest {
    @Test fun resumableUploadRecoversWithHeadAndUsesSixMiBChunks() {
        var offset=0L; var failed=false; var signedBody=""; val chunks=mutableListOf<Int>()
        val server=HttpServer.create(InetSocketAddress("127.0.0.1",0),0)
        server.createContext("/") { x ->
            assertEquals("Bearer fixture-key",x.requestHeaders.getFirst("Authorization"))
            when {
                x.requestURI.path.endsWith("/resumable") -> {
                    assertEquals("7340032",x.requestHeaders.getFirst("Upload-Length")); assertTrue(x.requestHeaders.getFirst("Upload-Metadata").contains("bucketName"))
                    x.responseHeaders.add("Location","/upload/resumable/fixture"); x.sendResponseHeaders(201,-1)
                }
                x.requestMethod=="PATCH" -> {
                    assertEquals(offset.toString(),x.requestHeaders.getFirst("Upload-Offset")); val bytes=x.requestBody.readBytes(); chunks+=bytes.size; offset+=bytes.size
                    if(!failed) { failed=true; x.sendResponseHeaders(503,-1) } else { x.responseHeaders.add("Upload-Offset",offset.toString()); x.sendResponseHeaders(204,-1) }
                }
                x.requestMethod=="HEAD" -> { x.responseHeaders.add("Upload-Offset",offset.toString()); x.sendResponseHeaders(200,-1) }
                x.requestURI.path.contains("/sign/") -> {
                    signedBody=x.requestBody.reader().readText(); val bytes="{\"signedURL\":\"/object/sign/catalog-audio/fixture.mp3?token=fixture\"}".toByteArray()
                    x.sendResponseHeaders(200,bytes.size.toLong()); x.responseBody.write(bytes)
                }
                else -> x.sendResponseHeaders(500,-1)
            }; x.close()
        }
        server.start()
        val file=Files.createTempFile("melody-tus-",".tmp")
        try {
            java.io.RandomAccessFile(file.toFile(),"rw").use { it.setLength(7*MediaValidation.MIB) }
            val origin="http://127.0.0.1:${server.address.port}"
            val t=SupabaseStorageTransport(URI("$origin/storage/v1"),URI("$origin/upload/resumable"),"fixture-key",true)
            t.upload(MediaKind.AUDIO,"fixture/fixture.wav",file,ValidMedia("audio/wav","wav",Files.size(file)))
            assertEquals(listOf(6*1048576,1048576),chunks); assertEquals(7*MediaValidation.MIB,offset)
            assertTrue(t.signedAudio("fixture.mp3").startsWith(origin)); assertEquals("{\"expiresIn\":1800}",signedBody)
        } finally { server.stop(0); Files.delete(file) }
    }
}

class StorageStandardTransportTest {
    @Test fun standardUploadAndNestedOrphanListing() {
        val server=HttpServer.create(InetSocketAddress("127.0.0.1",0),0); var bytes=0
        server.createContext("/") { x ->
            when {
                x.requestURI.path.contains("/list/") -> {
                    val body=x.requestBody.reader().readText()
                    val rows=if(body.contains("\"prefix\":\"\"")) "[{\"name\":\"legacy\",\"id\":null}]" else "[{\"name\":\"old.png\",\"id\":\"fixture\"}]"
                    val payload=rows.toByteArray(); x.sendResponseHeaders(200,payload.size.toLong()); x.responseBody.write(payload)
                }
                else -> { assertEquals("false",x.requestHeaders.getFirst("x-upsert")); bytes=x.requestBody.readBytes().size; x.sendResponseHeaders(200,-1) }
            }; x.close()
        }; server.start()
        val file=Files.createTempFile("melody-standard-",".tmp")
        try {
            Files.write(file,Fixtures.png()); val origin="http://127.0.0.1:${server.address.port}"
            val t=SupabaseStorageTransport(URI("$origin/storage/v1"),URI("$origin/upload/resumable"),"fixture",true)
            t.upload(MediaKind.ARTWORK,"fixture/fixture.png",file,ValidMedia("image/png","png",Files.size(file)))
            assertEquals(Files.size(file).toInt(),bytes)
            assertEquals(listOf("legacy/old.png"),t.list(MediaKind.ARTWORK))
            assertEquals("$origin/storage/v1/object/public/album-artwork/fixture/fixture.png",t.publicUrl(MediaKind.ARTWORK,"fixture/fixture.png"))
        } finally { server.stop(0); Files.delete(file) }
    }
}
