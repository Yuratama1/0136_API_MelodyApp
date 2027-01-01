
# T-15F — Backend Integration Contract

Project: Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile
Baseline: SRS Melody v0.1
Backend: Supabase Auth, PostgreSQL, PostgREST, Supabase Storage
Status: DRAFT — PENDING PM REVIEW

## 1. Purpose

Dokumen ini menetapkan kontrak integrasi antara aplikasi Android
Melody dan layanan backend Supabase.

Dokumen ini tidak membuat custom REST API server baru.

Android berkomunikasi melalui:

1. Supabase Auth untuk autentikasi dan pengelolaan sesi.
2. Supabase REST/PostgREST untuk data katalog dan data personal.
3. Supabase Storage untuk file audio dan gambar.
4. MusicBrainz Public API untuk pencarian metadata publik sesuai
   ketentuan T-15G.

## 2. Scope

Integrasi backend mencakup sembilan entitas:

- users
- songs
- artists
- albums
- genres
- playlists
- playlist_songs
- favorites
- play_history

Tidak diperbolehkan menambahkan tabel, kolom, atau fitur baru
tanpa persetujuan Project Owner.

## 3. Authentication Contract

### 3.1 Registration

Registration menggunakan Supabase Auth.

Ketentuan:

- Email wajib valid.
- Password mengikuti konfigurasi Supabase Auth.
- display_name wajib tersedia.
- Role awal selalu user.
- User tidak boleh menentukan role admin melalui metadata signup.
- Profil dibuat melalui mekanisme provisioning yang telah
  diimplementasikan pada T-15C.

### 3.2 Email Verification

Email confirmation wajib aktif.

Akun yang belum terverifikasi tidak boleh dianggap sebagai
pengguna terautentikasi yang memenuhi persyaratan akses fitur.

### 3.3 Login

Login menggunakan email dan password melalui Supabase Auth.

Sesi autentikasi dikelola oleh Supabase SDK.

### 3.4 Session

Access token digunakan untuk request yang membutuhkan
autentikasi.

Refresh token tidak boleh ditampilkan pada log aplikasi.

Service Role Key tidak boleh disimpan dalam aplikasi Android.

### 3.5 Password Recovery

Password recovery menggunakan mekanisme Supabase Auth.

Redirect URL harus mengikuti konfigurasi resmi aplikasi
yang telah disetujui.

## 4. Database Integration Contract

### 4.1 Catalog Tables

Tabel katalog:

- artists
- albums
- genres
- songs

Ketentuan akses:

- User terautentikasi dapat membaca katalog.
- Admin dapat melakukan operasi pengelolaan katalog.
- User biasa tidak boleh menulis data katalog.

### 4.2 User Profile

Tabel: users

Ketentuan:

- User hanya dapat membaca profil sendiri.
- User hanya dapat memperbarui display_name dan avatar.
- User tidak dapat mengubah id, role, atau created_at.
- Penghapusan profil tidak disediakan sebagai operasi
  individual dari aplikasi.

### 4.3 Playlist

Tabel:

- playlists
- playlist_songs

Ketentuan:

- User hanya dapat mengakses playlist miliknya.
- Playlist kosong diperbolehkan.
- Song yang sama tidak boleh dimasukkan dua kali
  dalam playlist yang sama.
- Playlist cover disimpan pada Android Internal Storage.
- Playlist cover bukan objek Supabase Storage.

### 4.4 Favorites

Tabel: favorites

Ketentuan:

- User hanya dapat membaca favorites miliknya.
- User dapat menambah dan menghapus favorite miliknya.
- Kombinasi user_id dan song_id tidak boleh duplikat.

### 4.5 Play History

Tabel: play_history

Ketentuan:

- User hanya dapat membaca history miliknya.
- User tidak dapat menghapus history individual.
- Pemutaran berulang dapat menghasilkan record terpisah
  jika memenuhi aturan threshold D-13.
- Threshold harus dihitung berdasarkan waktu pemutaran aktual.
- Pause dan buffering tidak menambah waktu pemutaran.
- Seek melewati threshold tidak dianggap sebagai
  pemutaran aktual.

## 5. Storage Integration Contract

### 5.1 Buckets

Bucket yang digunakan:

- catalog-audio
- album-artwork
- artist-images

Playlist cover tidak termasuk dalam bucket tersebut.

### 5.2 Catalog Audio

- Bucket bersifat private.
- User terautentikasi dapat membaca audio.
- Hanya Admin dapat melakukan upload, update, dan delete.
- Aplikasi memperoleh Signed URL untuk playback.
- Database menyimpan object path, bukan Signed URL permanen.

Signed URL expiry dan refresh masih TBD.

### 5.3 Album Artwork

- Bucket bersifat public.
- Public URL digunakan untuk membaca artwork.
- Hanya Admin dapat melakukan perubahan objek.

### 5.4 Artist Images

- Bucket bersifat public.
- Public URL digunakan untuk membaca gambar artis.
- Hanya Admin dapat melakukan perubahan objek.

### 5.5 File Validation

Batas file:

| File | Maksimum |
|---|---:|
| MP3 | 20 MB |
| WAV | 50 MB |
| Album Artwork | 5 MB |
| Artist Images | 5 MB |

MIME allowlist:

| Kategori | MIME |
|---|---|
| Audio | audio/mpeg |
| Audio | audio/wav |
| Image | image/jpeg |
| Image | image/png |
| Image | image/webp |

Validasi harus memperhatikan:

- MIME type
- Ekstensi
- Isi file
- Batas ukuran sesuai kategori

File audio di atas 6 MB menggunakan resumable upload.

## 6. REST/PostgREST Contract

Integrasi database menggunakan Supabase REST/PostgREST.

Tidak diperbolehkan membuat endpoint custom yang menggantikan
operasi tabel tanpa persetujuan.

Operasi mengikuti tabel dan hak akses yang telah ditetapkan
melalui RLS T-15D.

Nama kolom dan tipe data harus mengikuti migration database
yang telah diterima.

Request tidak boleh mengirim kolom yang tidak tersedia
dalam schema.

## 7. Authorization Contract

Authorization harus ditegakkan oleh backend.

Aturan utama:

- User biasa tidak dapat menulis katalog.
- User tidak dapat membaca profil user lain.
- User tidak dapat mengakses playlist milik user lain.
- User tidak dapat mengakses favorites milik user lain.
- User tidak dapat membaca history milik user lain.
- User tidak dapat mengubah role dirinya sendiri.
- Hanya Admin dapat mengelola objek Storage.

Client-side validation tidak menggantikan RLS.

## 8. Error Handling Contract

Aplikasi harus menangani respons kegagalan secara aman.

Kategori error:

- Authentication error
- Authorization error
- Validation error
- Resource not found
- Conflict
- Rate limit
- Network error
- Server error

Ketentuan:

- Jangan menampilkan credential atau token.
- Jangan menampilkan SQL internal kepada pengguna.
- Jangan menganggap request berhasil sebelum respons
  backend menyatakan berhasil.
- Error harus dapat ditelusuri melalui log tanpa
  menyimpan informasi sensitif.

HTTP status dan payload error aktual mengikuti respons
layanan Supabase yang digunakan.

## 9. Security Requirements

- Service Role Key dilarang berada di Android.
- Secret tidak boleh masuk repository.
- Semua operasi personal harus tunduk pada RLS.
- Authorization tidak boleh hanya bergantung pada UI.
- Admin role harus diverifikasi melalui sumber data
  backend yang tepercaya.
- Token dan credential tidak boleh dicatat ke log.

## 10. Out of Scope

Hal berikut tidak termasuk implementasi yang otomatis
disetujui oleh dokumen ini:

- Custom Express.js API server.
- Supabase Edge Function baru.
- Sistem streaming audio baru.
- Sistem rekomendasi musik.
- Social features.
- Public user profile.
- Playlist cover cloud storage.
- Automatic orphan Storage cleanup.
- Signed URL expiry policy baru.

Perubahan scope membutuhkan persetujuan Project Owner.

## 11. Open Decisions

Hal yang masih membutuhkan keputusan:

1. Signed URL expiry dan refresh mechanism.
2. Storage orphan cleanup strategy.
3. Centralized MusicBrainz rate limiter implementation.
4. Final integration environment configuration.

TBD tidak boleh diisi dengan asumsi Engineer.

## 12. Acceptance Criteria

T-15F dapat diajukan untuk review apabila:

1. Kontrak konsisten dengan SRS v0.1.
2. Seluruh sembilan tabel tercakup.
3. Authentication contract konsisten dengan T-15C.
4. Authorization contract konsisten dengan T-15D.
5. Storage contract konsisten dengan D-05 sampai D-09.
6. Tidak ada service-role secret pada sisi Android.
7. Tidak ada endpoint atau tabel baru tanpa persetujuan.
8. Seluruh TBD ditandai dengan jelas.
9. Android integration dapat menggunakan kontrak ini
   tanpa mengubah requirement backend.

## 13. Review Status

Status: DRAFT — NOT YET ACCEPTED

Reviewer: AI Project Manager
Project Owner: User

Implementation status must be verified against the
actual repository and test evidence.

## Package 2 implemented Storage contract — superseding addendum

The explicit Package 2 task resolves the earlier Storage TBDs. This addendum supersedes older conflicting Storage expiry/refresh/upload statements above. Package 1's approved Ktor support service remains in place; Supabase PostgREST is still the primary catalog/library API. MusicBrainz remains inactive. See `docs/T-15_PACKAGE_2_STORAGE_DECISION_AMENDMENT.md` for H-01–H-12 and authority.

Enable Storage routes with `STORAGE_ENABLED=true`. Additional environment settings: `STORAGE_DB_URL`, `STORAGE_DB_USERNAME=melody_storage_login`, `STORAGE_DB_PASSWORD`, `STORAGE_API_URL` (trusted HTTPS base ending `/storage/v1`), `STORAGE_TUS_URL` (trusted direct Storage HTTPS URL ending `/storage/v1/upload/resumable`), `STORAGE_SERVICE_ROLE_KEY` (isolated server-side legacy service-role JWT), and `STORAGE_WORK_DIR` (private persistent directory, mode 0700). Supply existing Package 1 JWT configuration. Start with `./gradlew :service:run`. No credential belongs in Git or Android.

- `POST /api/v1/catalog-files/{kind}/{id}`: bearer JWT, current database Admin role required; kind=`audio|artwork|artist`, id=existing catalog UUID. Raw binary request body; Content-Type=allowlisted MIME, `X-File-Name`=safe original basename used only for validation, `X-Expected-Path`=current path or `none` for SQL NULL. 200 response: `operation_id`, `bucket`, `object_path`, `previous_path`. A stale reference returns 409. Multipart is not accepted. Only supported static JPEG/PNG/WebP, MP3 Layer III, and PCM/IEEE-float WAV are accepted after content validation. Unsupported codec/animated variants are rejected.
- `POST /api/v1/songs/{id}/audio-url`: bearer JWT reverified on every request, current user must still exist. 200 `{url,expires_in:1800}` with `Cache-Control: no-store`. Refresh calls the same endpoint; on 401 refresh the Auth session/re-authenticate before retry; on 502/503 retry with backoff. Never persist the URL in a catalog row. Client direct signing is denied by an operation-aware restrictive gate.
- `GET /api/v1/catalog-files/{kind}/{id}/public-url`: public artwork/artist URL only; `audio` is rejected.
- `GET /api/v1/storage/orphan-candidates/{kind}`: Admin only; returns bucket, candidates, `deletion_performed=false`. Results are advisory snapshots, not deletion authorization.

Errors use `{error:code}` without internal details. Codes: 400 invalid filename/kind/UUID, 401 unauthorized, 403 admin_required, 404 catalog_record_not_found/file_not_found, 409 reference_conflict/unsafe_stored_path, 413 file_too_large, 415 unsupported_media_type, 422 empty_file/invalid_media_content, 428 expected_path_required, 429 upload_capacity_reached, 502 upload/signing failure, 503 database/storage unavailable. A connection/commit uncertainty can require manual reconciliation even when the caller receives an error.

Limits: MP3 20 MiB, WAV 50 MiB, artwork and artist image 5 MiB. Audio >6,000,000 bytes uses TUS with 6 MiB chunks, offset validation, bounded HEAD-based retry, and no upsert. Request concurrency is two validations per process, body copied in bounded chunks to private temporary files, images limited to 16 million pixels. Temporary media files are removed on completion/failure; an abrupt process crash may leave temporary files for operator inspection.

Replacement never deletes or overwrites the old object. If upload succeeds but reference update fails, retain the object and private operation journal for reconciliation. Check current DB references before considering cleanup; this package has no physical deletion endpoint and performs no automatic cleanup. Unknown commit results must be resolved by reading the DB, not blindly deleting the uploaded object. Journal states are `pending`, `upload_uncertain`, `uploaded`, `reference_uncertain`, `attached`; journals contain no signed URL, token or credential. Back up the private journal directory separately and monitor disk use. This is not a distributed transaction or automatic restart-resume worker.

Local verification uses PostgreSQL metadata/Auth fixtures, media decoders, real restricted-role JDBC, and a loopback mock Storage server. Live Supabase Storage/API delivery, gateway credentials and managed operation helper behavior are NOT VERIFIED. Migration must fail if the helper is absent. Do not deploy either Storage migration in isolation without reviewing the full approved allowlist and final restrictive policies.
