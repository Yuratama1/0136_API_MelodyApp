package melody

import java.sql.Connection
import java.sql.SQLException
import java.util.UUID
import kotlinx.serialization.Serializable

@Serializable
data class Metadata(
    val kind: String, val label: String, val notes: String? = null,
    val artist: String? = null, val album: String? = null, val genre: String? = null,
    val year: Int? = null, val duration: Int? = null, val mbid: String? = null,
) {
    fun validate(hasFile: Boolean): MediaKind? {
        require(label.isNotBlank())
        listOfNotNull(artist, album, genre, mbid).forEach { uuid(it) }
        if (kind != "song") require(album == null && genre == null && duration == null && mbid == null)
        if (kind != "album") require(year == null)
        if (kind in listOf("song","album")) require(artist != null && notes == null)
        else require(artist == null)
        return when (kind) {
            "genre" -> { require(!hasFile); null }
            "artist" -> MediaKind.ARTIST
            "album" -> { require(year == null || year in 1900..2100); MediaKind.ARTWORK }
            "song" -> { require(hasFile && (duration ?: 0) > 0); MediaKind.AUDIO }
            else -> throw IllegalArgumentException()
        }
    }
}

@Serializable data class Created(val id: String, val path: String?)

// An uncertain commit must never trigger deletion of potentially attached media.
class UnknownCommit : Exception()

fun Connection.insertCatalog(user: UUID, id: UUID, m: Metadata, path: String?) {
    autoCommit = false
    try {
        prepareStatement("select set_config('melody.verified_user', ?, true)").use {
            it.setString(1,user.toString())
            it.execute()
        }
        val (sql, values) = when (m.kind) {
            "genre" -> "genres(id,name,description) values(?,?,?)" to listOf(m.notes)
            "artist" -> "artists(id,name,bio,image_path) values(?,?,?,?)" to listOf(m.notes,path)
            "album" -> "albums(id,title,artist_id,release_year,cover_path) values(?,?,?,?,?)" to
                listOf(uuid(m.artist!!),m.year,path)
            "song" -> "songs(id,title,artist_id,album_id,genre_id,duration,audio_path,external_id) values(?,?,?,?,?,?,?,?)" to
                listOf(uuid(m.artist!!),m.album?.let(::uuid),m.genre?.let(::uuid),m.duration,requireNotNull(path),m.mbid?.lowercase())
            else -> throw IllegalArgumentException()
        }
        prepareStatement("insert into public.$sql").use { statement ->
            statement.setObject(1,id)
            statement.setString(2,m.label.trim())
            values.forEachIndexed { i,v -> statement.setObject(i+3,v) }
            check(statement.executeUpdate()==1)
        }
    } catch (e: SQLException) {
        rollback()
        throw when (e.sqlState) {
            "23505" -> StorageProblem(409,if ("songs_recording_mbid" in e.message.orEmpty()) "duplicate_mbid" else "duplicate_catalog")
            "23503" -> StorageProblem(409,"invalid_relation")
            "42501" -> StorageProblem(403,"admin_required")
            else -> e
        }
    }
    try { commit() } catch (_: Exception) { throw UnknownCommit() }
}
