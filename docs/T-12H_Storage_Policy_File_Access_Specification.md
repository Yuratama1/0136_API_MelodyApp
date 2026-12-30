# T-12H — Supabase Storage Policy and File Access Specification

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** Storage design specification only; no bucket, policy, object, or deployment changes  
**Governing baseline:** SRS Melody v0.1 (locked), T-11B, T-11E D-05–D-09, T-12D, and approved backend decisions

## 1. Tujuan

Menetapkan rancangan penyimpanan file katalog Melody pada Supabase Storage, termasuk pemisahan bucket, akses baca/tulis, batas ukuran, MIME validation, referensi object path, dan strategi URL.

Dokumen ini hanya spesifikasi desain. Tidak ada bucket, Storage policy, object, SQL, migration, konfigurasi project, atau deployment yang dibuat maupun diubah.

## 2. Baseline dan Batas Scope

1. SRS Melody v0.1 tetap terkunci.
2. T-11B menjadi baseline pemetaan Storage dan akses.
3. T-11E D-05 sampai D-09 menjadi keputusan teknis yang mengikat.
4. Storage menggunakan tiga kategori bucket: Catalog Audio, Album Artwork, dan Artist Images.
5. Playlist cover tetap berada di Android Internal Storage; tidak diunggah ke bucket Storage.
6. Bucket Catalog Audio bersifat private; Album Artwork dan Artist Images bersifat public.
7. Upload, update, dan delete objek katalog hanya untuk Admin melalui jalur tepercaya.
8. File URL yang bersifat sementara tidak disimpan sebagai referensi permanen di database.
9. Tidak menambah tabel/kolom atau fitur tanpa persetujuan.
10. Implementasi memerlukan task terpisah dan persetujuan Project Owner.

## 3. Referensi Keputusan

| Referensi | Ketentuan |
|---|---|
| T-11B §3/§11 | Audio private; artwork dan artist image public; playlist cover lokal Android |
| T-11B §5 | `songs.audio_path`, `albums.cover_path`, `artists.image_path`; `playlists.cover_path` lokal |
| T-11E D-05 | Bucket terpisah: Catalog Audio, Album Artwork, Artist Images; nama final TBD |
| T-11E D-06 | MP3 20 MB, WAV 50 MB, artwork 5 MB, artist image 5 MB; file >6 MB resumable upload |
| T-11E D-07 | MIME allowlist dan validasi MIME, ekstensi, serta isi file; tanpa wildcard |
| T-11E D-08 | Audio private; artwork/artist image public; writes Admin-only |
| T-11E D-09 | Signed URL audio; public URL artwork/artist image; simpan object path, bukan Signed URL |

## 4. Storage Bucket Architecture

| Logical bucket | Visibility | Isi | Database reference |
|---|---|---|---|
| Catalog Audio | Private | File audio lagu | `songs.audio_path` |
| Album Artwork | Public | Artwork/cover album | `albums.cover_path` |
| Artist Images | Public | Gambar artist | `artists.image_path` |

**Catatan:** nama fisik bucket belum diputuskan. Label pada tabel di atas adalah nama kategori logis dari D-05, bukan nama bucket final yang boleh langsung dipakai dalam kode.

### 4.1 File yang tidak masuk bucket

- Playlist cover menggunakan Android Internal Storage sesuai T-11B dan SRS.
- Tidak dibuat bucket playlist cover.
- `users.avatar` tetap kolom opsional yang sudah ada. Pemetaan avatar pengguna ke bucket, object path, atau sumber lain belum diputuskan; jangan menganggapnya otomatis memakai Artist Images.
- Tidak ada bucket tambahan yang dibuat untuk avatar atau kategori lain pada tahap ini.

## 5. Access Control Matrix

| Bucket | Public read | Authenticated read | Admin upload | Admin update | Admin delete |
|---|---|---|---|---|---|
| Catalog Audio (private) | Tidak | Ya, melalui Storage authorization/RLS | Ya | Ya | Ya |
| Album Artwork (public) | Ya | Ya | Ya | Ya | Ya |
| Artist Images (public) | Ya | Ya | Ya | Ya | Ya |

Persyaratan:
1. Public bucket hanya berarti objek dapat dibaca publik; bukan berarti publik boleh mengunggah, mengganti, atau menghapus objek.
2. Write operation tetap harus dibatasi ke Admin melalui policy Storage dan privilege tepercaya.
3. Identitas dan role Admin tidak boleh berasal dari metadata client yang dapat dimanipulasi.
4. Catalog Audio tetap private. Pengguna aplikasi yang terautentikasi dapat memperoleh akses baca melalui mekanisme Storage yang diotorisasi.
5. Tidak ada hak tulis untuk user biasa pada ketiga bucket.
6. Akses Admin ke katalog tidak memberikan akses otomatis ke data personal pengguna.

## 6. URL and Object Reference Strategy

### 6.1 Catalog Audio

- Audio menggunakan Signed URL untuk playback.
- Android memperoleh URL melalui Supabase Kotlin SDK sesuai D-09.
- Signed URL merupakan URL akses sementara dan tidak disimpan permanen pada kolom database.
- `songs.audio_path` menyimpan referensi object path.
- Akses untuk membuat Signed URL harus mengikuti autentikasi dan Storage RLS.
- Masa berlaku URL, refresh strategy, dan perilaku ketika URL kedaluwarsa masih TBD.

### 6.2 Album Artwork and Artist Images

- Artwork album dan gambar artist memakai Public URL.
- Database menyimpan object path pada `albums.cover_path` dan `artists.image_path`, bukan URL yang dibentuk permanen jika keputusan path-based tetap menjadi acuan.
- Public URL dapat dibentuk/diperoleh dari konfigurasi bucket dan object path.
- Perubahan nama bucket atau object path harus mempertimbangkan referensi database dan file yang sudah ada.

### 6.3 Object Path Requirements

- Object path harus stabil dan dapat dipetakan ke row katalog yang tepat.
- Object path tidak boleh diganti dengan Signed URL.
- Penamaan folder, format nama file, penggunaan UUID, penanganan ekstensi, dan collision strategy belum diputuskan.
- Client tidak boleh dapat menulis ke path objek milik katalog tanpa otorisasi Admin.
- Path tidak boleh memuat secret, token, atau informasi sensitif.

## 7. File Size Limits

Batas per file sesuai D-06:

| Kategori file | Batas |
|---|---:|
| MP3 | 20 MB |
| WAV | 50 MB |
| Album Artwork | 5 MB |
| Artist Images | 5 MB |

Persyaratan:
- Audio bucket perlu mendukung batas sampai 50 MB untuk WAV.
- Validasi MP3 tetap dibatasi 20 MB meskipun bucket audio mendukung 50 MB.
- Artwork album dan artist image masing-masing maksimal 5 MB.
- File lebih dari 6 MB menggunakan resumable upload sesuai D-06.
- Batas kapasitas total Storage dan bandwidth Supabase Free harus dipantau; batas per file tidak menjamin kapasitas total tersedia.
- Satuan MB dan batas implementasi byte yang tepat perlu diselaraskan saat implementasi agar tidak terjadi ambiguitas pembulatan.

## 8. MIME Type and Content Validation

Allowlist D-07:

| File category | MIME type yang diizinkan |
|---|---|
| Audio | `audio/mpeg` |
| Audio | `audio/wav` |
| Artwork | `image/jpeg` |
| Artwork | `image/png` |
| Artwork | `image/webp` |
| Artist image | `image/jpeg` |
| Artist image | `image/png` |
| Artist image | `image/webp` |

Validasi wajib mencakup:
1. MIME type yang dikirim saat upload.
2. Ekstensi file yang konsisten dengan kategori dan MIME.
3. Pemeriksaan isi/signature file agar MIME atau ekstensi palsu tidak diterima.
4. Batas ukuran file sesuai kategori.
5. Penolakan MIME wildcard dan tipe yang tidak ada pada allowlist.

MIME dari client tidak boleh menjadi satu-satunya bukti jenis file. Detail mekanisme pemeriksaan konten dan lokasi validasi tepercaya belum diputuskan dan harus menjadi bagian task implementasi.

## 9. Upload, Update, and Delete Lifecycle

### 9.1 Upload

- Upload objek katalog hanya Admin.
- File harus lolos validasi ukuran, MIME, ekstensi, dan isi.
- Row database yang mereferensikan file harus menggunakan object path yang benar.
- Urutan upload file dan penyimpanan referensi database harus dirancang agar kegagalan salah satu langkah tidak meninggalkan referensi rusak atau objek yatim tanpa penanganan.
- Retry upload tidak boleh menghasilkan referensi ganda atau menimpa objek lain secara tidak sengaja.

### 9.2 Update/Replacement

- Update objek hanya Admin.
- Penggantian artwork/audio/image harus mempertahankan konsistensi antara object path dan row database.
- Strategi overwrite versus upload object baru lalu update reference belum diputuskan.
- Jika object path berubah, referensi database harus diperbarui secara konsisten.

### 9.3 Delete

- Penghapusan objek hanya Admin.
- Kebijakan penghapusan file saat row katalog dihapus atau referensi berubah masih TBD.
- Jangan mengasumsikan penghapusan row database otomatis menghapus object Storage.
- Jangan menghapus object yang masih direferensikan oleh row lain.
- Cleanup objek yatim memerlukan kebijakan, audit, dan mekanisme tersendiri sebelum implementasi.

## 10. Security Requirements

1. Catalog Audio harus tetap private dan tidak dapat diakses melalui public URL.
2. Signed URL hanya diberikan setelah otorisasi baca berhasil.
3. Signed URL tidak disimpan dalam database, source code, atau log permanen.
4. Album Artwork dan Artist Images public-read, tetapi write tetap Admin-only.
5. User biasa tidak dapat upload, overwrite, move, atau delete objek katalog.
6. Policy Storage harus memeriksa role dari sumber tepercaya.
7. Service Role Key tidak boleh berada di APK atau repository publik.
8. Validasi file tidak hanya mengandalkan nama atau MIME yang diberikan client.
9. Error response tidak membocorkan secret, token, atau konfigurasi internal.
10. Akses file harus diuji langsung melalui Storage API, bukan hanya melalui tampilan aplikasi.

## 11. Open Decisions Before Implementation

| ID | Keputusan yang dibutuhkan | Status |
|---|---|---|
| H-01 | Nama fisik final tiga bucket | TBD |
| H-02 | Struktur folder dan object naming convention | TBD |
| H-03 | Masa berlaku Signed URL audio | TBD |
| H-04 | Refresh/retry behavior ketika Signed URL kedaluwarsa | TBD |
| H-05 | Mekanisme validasi isi file dan lokasi enforcement tepercaya | TBD |
| H-06 | Batas byte final dan interpretasi MB | TBD |
| H-07 | Overwrite vs versioned object replacement | TBD |
| H-08 | Urutan transaksi upload dan update referensi database | TBD |
| H-09 | Orphan object detection dan cleanup policy | TBD |
| H-10 | Pemetaan `users.avatar` | TBD |
| H-11 | Kebijakan cache/CDN dan invalidasi untuk public artwork/images | TBD |
| H-12 | Prosedur pemulihan jika upload berhasil tetapi update row gagal | TBD |

Penyelesaian TBD tidak boleh mengubah keputusan yang telah disetujui tanpa persetujuan PM dan Project Owner.

## 12. Verification Plan for Future Implementation

Pengujian wajib dilakukan pada project development dengan file uji yang aman:

1. Anonymous request tidak dapat membaca Catalog Audio.
2. Authenticated user yang diizinkan dapat membaca Catalog Audio melalui mekanisme private access.
3. Signed URL audio tidak disimpan sebagai nilai permanen pada database.
4. Signed URL kedaluwarsa tidak lagi dapat digunakan sesuai expiry yang disetujui.
5. Public user dapat membaca Album Artwork dan Artist Images.
6. Public user tidak dapat upload, overwrite, atau delete pada bucket public.
7. User terautentikasi biasa tidak dapat melakukan write ke ketiga bucket.
8. Admin dapat upload sesuai allowlist dan batas ukuran.
9. MP3 di atas 20 MB ditolak.
10. WAV di atas 50 MB ditolak.
11. Artwork atau artist image di atas 5 MB ditolak.
12. File lebih dari 6 MB mengikuti resumable upload.
13. MIME tidak diizinkan ditolak.
14. Ekstensi dan MIME tidak cocok ditolak.
15. File dengan ekstensi/MIME palsu tetapi isi tidak sesuai ditolak.
16. Object path yang direferensikan database menunjuk objek yang benar.
17. Kegagalan upload/update/delete tidak meninggalkan kondisi inkonsisten tanpa terdeteksi.
18. Penghapusan katalog tidak menghapus objek yang masih direferensikan.
19. User biasa tidak dapat menebak atau mengakses objek private milik katalog tanpa otorisasi.
20. Secret dan Signed URL tidak masuk APK atau repository publik.

Bukti penerimaan meliputi policy inventory, hasil pengujian akses positif/negatif, validasi file, verifikasi object path, serta konfigurasi bucket yang telah direview. Screenshot UI saja tidak cukup.

## 13. Acceptance Criteria T-12H

- [ ] Tiga kategori bucket sesuai D-05 terdokumentasi tanpa mengarang nama fisik.
- [ ] Public/private access sesuai D-08.
- [ ] Admin-only write/update/delete dijelaskan.
- [ ] Signed URL audio dan public URL artwork/artist image sesuai D-09.
- [ ] Database menyimpan object path, bukan Signed URL permanen.
- [ ] Batas ukuran file sesuai D-06.
- [ ] Resumable upload untuk file >6 MB tercatat.
- [ ] MIME allowlist dan validasi MIME/ekstensi/isi sesuai D-07.
- [ ] Playlist cover tetap lokal Android.
- [ ] Pemetaan avatar dan seluruh TBD tercatat.
- [ ] Lifecycle upload/update/delete dan risiko orphan object dibahas.
- [ ] Verification plan mencakup akses, file validation, dan kegagalan operasi.
- [ ] Tidak ada bucket, Storage policy, object, SQL, migration, atau konfigurasi Supabase dibuat/dijalankan.

## 14. PM Disposition and Authorization Boundary

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026). Unresolved TBDs and implementation gates remain; acceptance does not authorize implementation.

Dokumen ini hanya spesifikasi desain. Pembuatan bucket, Storage policy, upload file, perubahan object, SQL/migration, konfigurasi Supabase, pengujian yang mengubah data, atau deployment memerlukan task implementasi tersendiri dan persetujuan Project Owner.

## 15. Riwayat Dokumen

| Versi | Keterangan |
|---|---|
| v0.1 | Draft awal spesifikasi Storage dan file access untuk review Project Owner |


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.
