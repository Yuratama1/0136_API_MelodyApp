package melody

import java.nio.file.Files
import java.nio.file.Path
import java.io.ByteArrayInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import javax.imageio.ImageIO
import java.util.zip.CRC32
import javazoom.jl.decoder.Bitstream
import javazoom.jl.decoder.Decoder

class StorageProblem(val status: Int, val code: String) : Exception(code)
enum class MediaKind(val bucket: String, val table: String, val column: String) {
    AUDIO("catalog-audio","songs","audio_path"),
    ARTWORK("album-artwork","albums","cover_path"),
    ARTIST("artist-images","artists","image_path");
    companion object { fun parse(s: String) = entries.find { it.name.lowercase()==s } ?: throw StorageProblem(400,"invalid_kind") }
}
data class ValidMedia(val mime: String, val extension: String, val size: Long)
object MediaValidation {
    const val MIB = 1048576L
    fun limit(kind: MediaKind, mime: String): Long = when {
        kind==MediaKind.AUDIO && mime=="audio/mpeg" -> 20*MIB
        kind==MediaKind.AUDIO && mime=="audio/wav" -> 50*MIB
        kind!=MediaKind.AUDIO && mime in listOf("image/jpeg","image/png","image/webp") -> 5*MIB
        else -> throw StorageProblem(415,"unsupported_media_type")
    }
    fun validate(path: Path, kind: MediaKind, mime: String, name: String): ValidMedia {
        val max=limit(kind,mime)
        val ext=when(mime) { "audio/mpeg"->"mp3"; "audio/wav"->"wav"; "image/jpeg"->"jpg"; "image/png"->"png"; else->"webp" }
        if (name.length !in 1..160 || name.any { it.code<32 || it=='/' || it=='\\' || it==':' } || name.contains("..") || !name.lowercase().endsWith(".$ext") && !(ext=="jpg" && name.lowercase().endsWith(".jpeg"))) throw StorageProblem(400,"invalid_filename")
        val size=Files.size(path)
        if(size==0L) throw StorageProblem(422,"empty_file")
        if(size>max) throw StorageProblem(413,"file_too_large")
        try {
            // Hard cap 50 MiB before allocation; request concurrency is bounded.
            val data=Files.readAllBytes(path)
            when(mime) {
                "audio/wav" -> wav(data)
                "audio/mpeg" -> mp3(data)
                else -> image(data,mime)
            }
        } catch(e: StorageProblem) { throw e
        } catch(_: Exception) { throw StorageProblem(422,"invalid_media_content") }
        return ValidMedia(mime,ext,size)
    }
    private fun need(ok: Boolean) { if(!ok) throw StorageProblem(422,"invalid_media_content") }
    private fun u16(b: ByteArray, n: Int)=ByteBuffer.wrap(b,n,2).order(ByteOrder.LITTLE_ENDIAN).short.toInt() and 65535
    private fun u32(b: ByteArray, n: Int)=ByteBuffer.wrap(b,n,4).order(ByteOrder.LITTLE_ENDIAN).int.toLong() and 0xffffffffL
    private fun tag(b: ByteArray,n: Int)=String(b,n,4,Charsets.US_ASCII)
    private fun wav(b: ByteArray) {
        need(b.size>=44 && tag(b,0)=="RIFF" && tag(b,8)=="WAVE" && u32(b,4)==b.size-8L)
        var pos=12; var format=0; var channels=0; var rate=0L; var bits=0; var align=0; var payload=0L
        while(pos+8<=b.size) {
            val len=u32(b,pos+4); need(len<=b.size-pos-8L); val start=pos+8
            when(tag(b,pos)) {
                "fmt " -> { need(format==0 && len>=16); format=u16(b,start); channels=u16(b,start+2); rate=u32(b,start+4); align=u16(b,start+12); bits=u16(b,start+14)
                    need(format in listOf(1,3) && channels in 1..8 && rate in 8000..192000 && bits in listOf(8,16,24,32,64) && align==channels*bits/8 && u32(b,start+8)==rate*align)
                    need(format!=3 || bits in listOf(32,64))
                }
                "data" -> { need(align>0 && len>0 && len%align==0L); payload+=len
                    if(format==3) { var j=start; while(j<start+len) {
                        val bb=ByteBuffer.wrap(b,j,bits/8).order(ByteOrder.LITTLE_ENDIAN)
                        need(if(bits==32) bb.float.isFinite() else bb.double.isFinite()); j+=bits/8
                    } }
                }
            }
            pos=(start+len+(len%2)).toInt()
        }
        need(pos==b.size && payload>0 && format!=0)
    }
    private fun mp3(b: ByteArray) {
        var p=0
        if(b.size>=10 && String(b,0,3,Charsets.US_ASCII)=="ID3") {
            need((6..9).all { b[it].toInt() and 128==0 }); var len=0
            for(i in 6..9) len=(len shl 7) or b[i].toInt()
            p=10+len; need(p<=b.size)
        }
        var count=0
        while(p<b.size) {
            if(b.size-p==128 && String(b,p,3,Charsets.US_ASCII)=="TAG") { p=b.size; break }
            need(p+4<=b.size)
            val h=ByteBuffer.wrap(b,p,4).int
            need(h ushr 21==2047)
            val version=(h ushr 19) and 3; val layer=(h ushr 17) and 3
            val bitrate=(h ushr 12) and 15; val sample=(h ushr 10) and 3
            need(version!=1 && layer==1 && bitrate in 1..14 && sample!=3)
            val rates=intArrayOf(44100,48000,32000); val rate=rates[sample]/when(version){3->1;2->2;else->4}
            val kbps=if(version==3) intArrayOf(0,32,40,48,56,64,80,96,112,128,160,192,224,256,320)[bitrate] else intArrayOf(0,8,16,24,32,40,48,56,64,80,96,112,128,144,160)[bitrate]
            val size=(if(version==3) 144000 else 72000)*kbps/rate+((h ushr 9) and 1)
            need(p+size<=b.size); p+=size; count++
        }
        need(count>0 && p==b.size)
        // Decode every frame without playing or writing audio; framing alone is insufficient.
        val stream=Bitstream(ByteArrayInputStream(b)); val decoder=Decoder(); var decoded=0
        try { while(true) { val header=stream.readFrame() ?: break; decoder.decodeFrame(header,stream); decoded++; stream.closeFrame() } } finally { stream.close() }
        need(decoded==count)
    }
    private fun image(b: ByteArray,mime: String) {
        when(mime) {
            "image/png" -> {
                need(b.size>=33 && b.take(8).toByteArray().contentEquals(byteArrayOf(-119,80,78,71,13,10,26,10)))
                var p=8; var ended=false
                while(p+12<=b.size) {
                    val n=ByteBuffer.wrap(b,p,4).int; need(n>=0 && n<=b.size-p-12)
                    val crc=CRC32().apply { update(b,p+4,n+4) }.value
                    need(crc==(ByteBuffer.wrap(b,p+8+n,4).int.toLong() and 0xffffffffL))
                    need(tag(b,p+4)!="acTL")
                    if(tag(b,p+4)=="IEND") { need(n==0); ended=true; p+=12; break }; p+=n+12
                }; need(ended && p==b.size)
            }
            "image/jpeg" -> need(b.size>4 && b[0]==(-1).toByte() && b[1]==(-40).toByte() && b[b.size-2]==(-1).toByte() && b.last()==(-39).toByte())
            "image/webp" -> {
                need(b.size>=20 && tag(b,0)=="RIFF" && tag(b,8)=="WEBP" && u32(b,4)==b.size-8L)
                var p=12; var payloads=0
                while(p+8<=b.size) {
                    val n=u32(b,p+4); need(n<=b.size-p-8L)
                    val chunk=tag(b,p); need(chunk!="ANIM" && chunk!="ANMF")
                    if(chunk=="VP8 " || chunk=="VP8L") payloads++
                    p=(p+8+n+n%2).toInt()
                }; need(p==b.size && payloads==1)
            }
        }
        ImageIO.setUseCache(false)
        ImageIO.createImageInputStream(ByteArrayInputStream(b)).use { input ->
            val readers=ImageIO.getImageReaders(input); need(readers.hasNext()); val r=readers.next()
            try {
                r.input=input; need(r.getWidth(0).toLong()*r.getHeight(0) in 1..16_000_000L)
                val expected=when(mime){"image/jpeg"->"JPEG";"image/png"->"PNG";else->"WebP"}; need(r.formatName.equals(expected,true))
                var warning=false; r.addIIOReadWarningListener { _,_ -> warning=true }
                need(r.read(0)!=null && !warning)
            } finally { r.dispose() }
        }
    }
}
