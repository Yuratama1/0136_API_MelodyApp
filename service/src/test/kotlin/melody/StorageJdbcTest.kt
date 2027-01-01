package melody

import java.util.UUID
import org.junit.Test
import org.junit.Assume
import kotlin.test.*

class StorageJdbcTest {
    @Test fun restrictedRoleReferenceCompareAndSwap() {
        Assume.assumeTrue(System.getenv("MELODY_STORAGE_TEST_DB_URL")!=null)
        val catalog=JdbcCatalogFiles(System.getenv("MELODY_STORAGE_TEST_DB_URL"),"")
        val admin=UUID.fromString("bc000000-0000-0000-0000-000000000001")
        val normal=UUID.fromString("bc000000-0000-0000-0000-000000000002")
        val album=UUID.fromString("bc100000-0000-0000-0000-000000000001")
        catalog.requireAdmin(admin); assertFailsWith<StorageProblem>{catalog.requireAdmin(normal)}
        val m=Metadata("song","Track",artist="bc200000-0000-0000-0000-000000000001",duration=1234,mbid=UUID.randomUUID().toString())
        val id=catalog.allocate()
        assertEquals(403,assertFailsWith<StorageProblem>{catalog.insert(normal,id,m,"fixture.wav")}.status)
        catalog.insert(admin,id,m,"fixture.wav")
        assertEquals("fixture.wav",catalog.reference(MediaKind.AUDIO,id))
        assertEquals("duplicate_mbid",assertFailsWith<StorageProblem>{catalog.insert(admin,catalog.allocate(),m,"other.wav")}.code)
        catalog.insert(admin,catalog.allocate(),Metadata("genre","New genre"),null)
        assertNull(catalog.reference(MediaKind.ARTWORK,album))
        val first="$album/${UUID.randomUUID()}.png"
        catalog.replace(admin,MediaKind.ARTWORK,album,null,first)
        assertEquals(first,catalog.reference(MediaKind.ARTWORK,album))
        assertEquals(409,assertFailsWith<StorageProblem>{catalog.replace(admin,MediaKind.ARTWORK,album,null,"$album/${UUID.randomUUID()}.png")}.status)
        assertEquals(first,catalog.reference(MediaKind.ARTWORK,album))
        assertEquals(403,assertFailsWith<StorageProblem>{catalog.replace(normal,MediaKind.ARTWORK,album,first,"$album/${UUID.randomUUID()}.png")}.status)
        assertEquals(setOf(first),catalog.references(MediaKind.ARTWORK))
        val start=java.util.concurrent.CountDownLatch(1)
        val pool=java.util.concurrent.Executors.newFixedThreadPool(2)
        try {
            val attempts=(1..2).map { pool.submit<Int> { start.await(); try { catalog.replace(admin,MediaKind.ARTWORK,album,first,"$album/${UUID.randomUUID()}.png"); 200 } catch(e: StorageProblem) { e.status } } }
            start.countDown()
            assertEquals(listOf(200,409),attempts.map { it.get(10,java.util.concurrent.TimeUnit.SECONDS) }.sorted())
        } finally { pool.shutdownNow() }
    }
}
