package melody

import java.nio.file.*
import java.nio.file.attribute.PosixFilePermissions
import java.awt.image.BufferedImage
import javax.imageio.ImageIO
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import kotlin.test.*
import org.junit.Test

object Fixtures {
    fun png()=ByteArrayOutputStream().also { ImageIO.write(BufferedImage(2,2,BufferedImage.TYPE_INT_RGB),"png",it) }.toByteArray()
    fun jpg()=ByteArrayOutputStream().also { ImageIO.write(BufferedImage(2,2,BufferedImage.TYPE_INT_RGB),"jpg",it) }.toByteArray()
    fun wav(samples: Int=100): ByteArray {
        val b=ByteBuffer.allocate(44+samples*2).order(ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()).putInt(36+samples*2).put("WAVEfmt ".toByteArray()).putInt(16).putShort(1).putShort(1).putInt(8000).putInt(16000).putShort(2).putShort(16).put("data".toByteArray()).putInt(samples*2)
        return b.array() // Synthetic silence; no music or recording.
    }
    fun mp3()=ByteArray(417*3).also { for(i in 0..2) { it[i*417]=0xff.toByte(); it[i*417+1]=0xfb.toByte(); it[i*417+2]=0x90.toByte() } }
}
class StorageTest {
    private fun validate(bytes: ByteArray,mime: String,name: String,kind: MediaKind=MediaKind.ARTWORK): ValidMedia {
        val file=Files.createTempFile("melody-validation-",".tmp")
        try { Files.write(file,bytes); return MediaValidation.validate(file,kind,mime,name) } finally { Files.delete(file) }
    }
    @Test fun pngDecoded() { assertEquals("png",validate(Fixtures.png(),"image/png","safe.png").extension) }
    @Test fun jpegDecoded() { assertEquals("jpg",validate(Fixtures.jpg(),"image/jpeg","safe.jpeg").extension) }
    @Test fun webpDecoded() { validate(java.util.Base64.getDecoder().decode("UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA"),"image/webp","safe.webp") }
    @Test fun wavDecoded() { validate(Fixtures.wav(),"audio/wav","safe.wav",MediaKind.AUDIO) }
    @Test fun mp3Decoded() { validate(Fixtures.mp3(),"audio/mpeg","safe.mp3",MediaKind.AUDIO) }
    @Test fun emptyRejected() { assertFailsWith<StorageProblem>{validate(byteArrayOf(),"image/png","safe.png")} }
    @Test fun truncatedRejected() { assertFailsWith<StorageProblem>{validate(Fixtures.png().dropLast(12).toByteArray(),"image/png","safe.png")} }
    @Test fun corruptPngPayloadRejected() { val data=Fixtures.png(); data[45]=(data[45].toInt() xor 1).toByte(); assertFailsWith<StorageProblem>{validate(data,"image/png","safe.png")} }
    @Test fun mismatchedMimeRejected() { assertFailsWith<StorageProblem>{validate(Fixtures.jpg(),"image/png","safe.png")} }
    @Test fun corruptedMp3Rejected() { assertFailsWith<StorageProblem>{validate(Fixtures.mp3().dropLast(1).toByteArray(),"audio/mpeg","safe.mp3",MediaKind.AUDIO)} }
    @Test fun corruptedWavRejected() { assertFailsWith<StorageProblem>{validate(Fixtures.wav().dropLast(1).toByteArray(),"audio/wav","safe.wav",MediaKind.AUDIO)} }
    @Test fun unsupportedMimeRejected() { assertFailsWith<StorageProblem>{validate(Fixtures.png(),"image/gif","safe.gif")} }
    @Test fun unsafeNamesRejected() { for(n in listOf("../x.png","a/b.png","a\\b.png","a.png\n","a.jpg")) assertFailsWith<StorageProblem>{validate(Fixtures.png(),"image/png",n)} }
    @Test fun sizeLimitsExact() {
        for((kind,mime,limit) in listOf(Triple(MediaKind.AUDIO,"audio/mpeg",20L),Triple(MediaKind.AUDIO,"audio/wav",50L),Triple(MediaKind.ARTWORK,"image/png",5L),Triple(MediaKind.ARTIST,"image/webp",5L))) {
            assertEquals(limit*MediaValidation.MIB,MediaValidation.limit(kind,mime))
            val file=Files.createTempFile("melody-large-",".tmp")
            try { java.io.RandomAccessFile(file.toFile(),"rw").use { it.setLength(limit*MediaValidation.MIB+1) }; val e=assertFailsWith<StorageProblem>{MediaValidation.validate(file,kind,mime,"x."+when(mime){"audio/mpeg"->"mp3";"audio/wav"->"wav";"image/webp"->"webp";else->"png"})}; assertEquals(413,e.status) } finally { Files.delete(file) }
        }
    }
    @Test fun wavAtLimitAccepted() { val data=Fixtures.wav(((50*MediaValidation.MIB-44)/2).toInt()); validate(data,"audio/wav","max.wav",MediaKind.AUDIO) }
    @Test fun imageBombRejected() { val b=Fixtures.png(); ByteBuffer.wrap(b,16,4).putInt(100000); assertFailsWith<StorageProblem>{validate(b,"image/png","bomb.png")} }
}

class FakeCatalog : CatalogFiles {
    val allocated=UUID.randomUUID()
    var unknown=false
    override fun allocate()=allocated
    override fun insert(user: UUID,id: UUID,metadata: Metadata,path: String?) {
        requireAdmin(user)
        assertEquals(allocated,id)
        if (unknown) throw UnknownCommit()
        if (fail) throw StorageProblem(409,"duplicate_mbid")
        this.path=path
    }
    val admin=UUID.randomUUID(); var path: String?=null; var fail=false; var race=false
    override fun requireAdmin(user: UUID) { if(user!=admin) throw StorageProblem(403,"admin_required") }
    override fun requireUser(user: UUID) { if(user!=admin) throw StorageProblem(401,"unauthorized") }
    override fun reference(kind: MediaKind,id: UUID)=path
    override fun replace(user: UUID,kind: MediaKind,id: UUID,expected: String?,path: String) { requireAdmin(user); if(fail) error("fixture db failure"); if(race || this.path!=expected) throw StorageProblem(409,"reference_conflict"); this.path=path }
    override fun references(kind: MediaKind)=setOfNotNull(path)
}
class FakeStorage : StorageTransport {
    val objects=mutableSetOf<String>(); var fail=false; var failSign=false
    var uploadedBytes: ByteArray? = null
    override fun upload(kind: MediaKind,path: String,file: Path,media: ValidMedia) { if(fail) error("fixture upload failure"); uploadedBytes=Files.readAllBytes(file); objects+=path }
    override fun signedAudio(path: String): String { if(failSign) throw StorageProblem(502,"signed_url_failed"); return "https://fixture.invalid/signed" }
    override fun publicUrl(kind: MediaKind,path: String)="https://fixture.invalid/${kind.bucket}/$path"
    override fun list(kind: MediaKind)=objects.toList()
    var failDelete=false
    var deletes=0
    override fun delete(target: NewObject) {
        deletes++
        if(failDelete) error("offline")
        check(objects.remove(target.path))
    }
}
class StorageLifecycleTest {
    private fun scenario(block:(StorageService,FakeCatalog,FakeStorage,Path)->Unit) {
        val dir=Files.createTempDirectory("melody-storage-test-",PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")))
        try { val c=FakeCatalog(); val t=FakeStorage(); block(StorageService(c,t,dir),c,t,dir) } finally { Files.walk(dir).use { it.sorted(Comparator.reverseOrder()).forEach(Files::delete) } }
    }
    private fun upload(s: StorageService,c: FakeCatalog)=s.upload(c.admin,MediaKind.ARTWORK,UUID.randomUUID(),c.path,"image/png","original.png",Fixtures.png().inputStream())
    @Test fun createLifecycle()=scenario { s,c,t,dir ->
        val m=Metadata("song","Demo",artist=c.admin.toString(),duration=500)
        val file=Files.write(dir.resolve("demo.wav"),Fixtures.wav())
        val media=MediaValidation.validate(file,MediaKind.AUDIO,"audio/wav","demo.wav")
        fun create()=s.persistNew(c.admin,m,file,media)
        assertFailsWith<IllegalArgumentException> { s.persistNew(c.admin,m,null,null) }
        assertFailsWith<StorageProblem> { s.persistNew(UUID.randomUUID(),m,file,media) }
        assertNull(s.persistNew(c.admin,Metadata("genre","Pop"),null,null).path)
        t.fail=true
        assertFailsWith<StorageProblem>{create()}
        assertEquals(0,t.deletes)
        t.fail=false
        val created=create()
        assertEquals(c.path,created.path)
        assertEquals(created.path,t.objects.single())
        c.fail=true
        assertEquals("duplicate_mbid",assertFailsWith<StorageProblem>{create()}.code)
        assertEquals(1,t.deletes)
        assertEquals(created.path,t.objects.single())
        t.failDelete=true
        assertEquals("orphan_cleanup_failed",assertFailsWith<StorageProblem>{create()}.code)
        assertTrue(Files.list(dir).use { paths -> paths.anyMatch { it.toString().endsWith("-orphan.json") } })
        c.unknown=true
        assertEquals("commit_unknown_check_catalog",assertFailsWith<StorageProblem>{create()}.code)
        assertEquals(2,t.deletes)
    }
    @Test fun versionedReplacement()=scenario { s,c,t,_ -> val first=upload(s,c); val second=upload(s,c); assertNotEquals(first.object_path,second.object_path); assertEquals(first.object_path,second.previous_path); assertEquals(2,t.objects.size); assertEquals(listOf(first.object_path),s.orphans(c.admin,MediaKind.ARTWORK).candidates) }
    @Test fun uploadFailurePreservesReference()=scenario { s,c,t,dir -> t.fail=true; assertFailsWith<StorageProblem>{upload(s,c)}; assertNull(c.path); assertTrue(Files.list(dir).use { it.anyMatch { p->p.fileName.toString().contains("upload_uncertain") } }) }
    @Test fun updateFailureLeavesRecoverableOrphan()=scenario { s,c,t,dir -> c.fail=true; assertFailsWith<StorageProblem>{upload(s,c)}; assertNull(c.path); assertEquals(1,s.orphans(c.admin,MediaKind.ARTWORK).candidates.size); assertTrue(Files.list(dir).use { it.anyMatch { p->p.fileName.toString().contains("reference_uncertain") } }); assertEquals(1,t.objects.size) }
    @Test fun concurrentReferenceFailurePreservesWinner()=scenario { s,c,t,_ -> c.path="old.png"; c.race=true; assertEquals(409,assertFailsWith<StorageProblem>{upload(s,c)}.status); assertEquals("old.png",c.path); assertEquals(1,t.objects.size) }
    @Test fun nonAdminNeverUploads()=scenario { s,_,t,_ -> assertEquals(403,assertFailsWith<StorageProblem>{s.upload(UUID.randomUUID(),MediaKind.ARTWORK,UUID.randomUUID(),null,"image/png","test.png",Fixtures.png().inputStream())}.status); assertTrue(t.objects.isEmpty()) }
    @Test fun signedUrlExpiresAndReauthenticates()=scenario { s,c,t,_ -> c.path="audio/fixture.mp3"; assertEquals(1800,s.audioUrl(c.admin,UUID.randomUUID()).expires_in); assertFailsWith<StorageProblem>{s.audioUrl(UUID.randomUUID(),UUID.randomUUID())}; t.failSign=true; assertFailsWith<StorageProblem>{s.audioUrl(c.admin,UUID.randomUUID())} }
    @Test fun noTempFileLeak()=scenario { s,c,_,dir -> upload(s,c); assertFalse(Files.list(dir).use { it.anyMatch { p->p.toString().endsWith(".tmp") } }) }
}
