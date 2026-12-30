# T-12I — Backend Integration, Security, and Performance Readiness

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** Readiness assessment and implementation-planning specification only  
**Governing baseline:** SRS Melody v0.1 (locked), accepted T-11B baseline, T-11E decisions, T-12C backup/restore readiness work, and T-12D–T-12H design specifications

## 1. Tujuan

T-12I mengonsolidasikan kesiapan teknis sebelum pekerjaan implementasi backend Melody dipecah menjadi task implementasi yang dapat diverifikasi. Pemeriksaan mencakup integrasi Android–Supabase, keamanan, database, Auth, RLS, Storage, observability, backup/restore, dan target performa.

Dokumen ini bukan bukti bahwa integrasi atau pengujian telah berhasil. Tidak ada source code aplikasi, SQL migration, konfigurasi Supabase, policy, bucket, data, atau deployment yang dibuat/diubah oleh dokumen ini.

## 2. Baseline dan Batasan

1. SRS Melody v0.1 tetap terkunci dan menjadi requirement baseline.
2. T-11B adalah baseline desain database dan RLS.
3. Keputusan teknis yang telah disetujui tetap mengikat; dokumen ini tidak mengubahnya.
4. Backend menggunakan Supabase Auth, PostgreSQL, PostgREST/Supabase REST API, RLS, dan Supabase Storage.
5. Android menggunakan Kotlin, Jetpack Compose, MVVM + Repository Pattern, Retrofit, Kotlin Serialization, Hilt, dan Media3 ExoPlayer sesuai arsitektur project.
6. Supabase Cloud development project yang sudah ada digunakan; tidak membuat project baru.
7. Supabase CLI digunakan untuk versioned migrations sesuai D-25. Tidak menggunakan local Supabase Stack/Docker pada tahap awal sesuai D-24.
8. GitHub adalah source of truth untuk source code, branch, commit, PR, dan bukti implementasi.
9. Tidak ada penambahan fitur, tabel, kolom, endpoint khusus, service terpisah, atau perubahan arsitektur tanpa persetujuan.
10. Task implementasi dan izin perubahan Supabase harus disetujui terpisah oleh Project Owner.

## 3. Referensi dan Keputusan yang Berlaku

| Referensi | Ketentuan |
|---|---|
| SRS v0.1 | Requirement fungsional dan nonfungsional baseline |
| T-11B | Sembilan tabel, relasi, deletion policy, Auth, RLS, Storage mapping |
| D-10 | Custom SMTP; email confirmation wajib; password reset dan email-change confirmation aktif; anonymous sign-in nonaktif |
| D-11 | MusicBrainz rate limit terpusat minimal 1,1 detik antar-request, queue, User-Agent, 503 backoff+jitter, caching |
| D-12 | Play History disimpan sampai akun dihapus; tidak ada auto-delete berdasarkan umur |
| D-13 | Threshold Play History: T = min(30.000 ms, 50% durasi); pause/buffering dikecualikan; seek melompati threshold tidak dihitung |
| D-14 | Target performa dan metadata pengujian |
| D-15 | Baseline accessibility Bahasa Indonesia |
| D-16 | Validasi display_name 3–50 karakter dan aturan terkait |
| D-17 | Admin pertama ditetapkan manual melalui jalur administratif tepercaya |
| D-18 | Database-generated UUID menggunakan gen_random_uuid(); users.id mengikuti Auth ID |
| D-20-R1 | Gunakan project Cloud `melody-development` pada Free Plan sebagai satu project development; tidak membuat project baru atau memakai Supabase Branching; tidak ada isolasi fisik dari production. Remote operation tetap memerlukan verifikasi target dan persetujuan eksplisit. |
| D-22 | Git governance melalui branch/PR |
| D-24 | Tidak menggunakan local Supabase Stack/Docker pada tahap awal |
| D-25 | Migration harus versioned |
| D-26 | Forward-fix dan backup/restore strategy |
| D-27 | Nama tabel plural snake_case |
| D-28 | pgAdmin tidak digunakan pada workflow awal |
| T-12C | Backup public schema dan validasi restore lokal dengan batasan yang terdokumentasi |
| T-12D | Data Dictionary |
| T-12E | Constraint, composite FK, dan index strategy |
| T-12F | Auth dan profile provisioning |
| T-12G | RLS policy specification |
| T-12H | Storage access specification |

## 4. Integration Architecture and Boundaries

### 4.1 Android to Supabase

- Android berkomunikasi menggunakan Supabase Auth, Supabase REST/PostgREST, dan Supabase Storage sesuai kebutuhan.
- Repository layer menjadi batas akses data dari ViewModel.
- Retrofit/Kotlin Serialization digunakan sesuai kontrak API yang disetujui; jangan membuat endpoint server khusus yang belum menjadi bagian arsitektur.
- Authentication token harus dikelola melalui mekanisme Auth yang aman dan tidak ditulis ke log.
- Client menggunakan anon/publishable key yang memang ditujukan untuk client bersama RLS; tidak pernah membawa service role key.
- Data yang dikirim client tetap dianggap tidak tepercaya dan harus divalidasi oleh backend/database.

### 4.2 Responsibilities

| Layer | Tanggung jawab |
|---|---|
| Compose UI | Menampilkan state, input, loading, success, empty, dan error |
| ViewModel | Mengelola UI state dan memanggil repository |
| Repository | Mengabstraksi sumber data dan operasi domain |
| Supabase Auth | Signup, signin, session, email verification, password recovery |
| PostgREST | Akses data sesuai schema, privilege, dan RLS |
| PostgreSQL | Constraint, relasi, trigger tepercaya, transaksi, dan integritas |
| Supabase Storage | Objek audio dan artwork sesuai bucket/policy |
| MusicBrainz integration | Metadata lookup sesuai rate-limit decision; bukan sumber utama katalog atau streaming audio |

Tidak ada keputusan bahwa MusicBrainz akan diakses melalui Edge Function. Mekanisme rate limiting terpusat masih memerlukan desain dan persetujuan tersendiri.

## 5. Integration Contract Readiness

Sebelum implementasi tiap fitur, kontrak operasi harus diturunkan dari SRS dan data dictionary. Minimal dokumentasikan:

1. Tabel/view yang diakses.
2. Operasi dan identitas pengguna yang dibutuhkan.
3. Input, output, nullable fields, dan validasi.
4. Constraint/FK yang dapat menyebabkan operasi ditolak.
5. RLS dan SQL privilege yang berlaku.
6. Error yang mungkin diterima client dan cara pemulihannya.
7. Pagination, sorting, filtering, dan batas hasil bila relevan.
8. Session/token requirements.
9. Loading, empty, retry, dan offline/network behavior.
10. Test cases untuk sukses dan penolakan akses.

Jangan mengarang endpoint, request body, response schema, atau pagination contract sebelum dipetakan ke requirement dan desain database yang disetujui.

## 6. Security Readiness

### 6.1 Authentication and Session

- Email confirmation wajib sesuai D-10.
- Password reset dan email-change confirmation aktif.
- Anonymous sign-in nonaktif.
- Session/token tidak dicatat ke log, screenshot bukti, atau repository.
- Signup harus konsisten dengan profile provisioning T-12F.
- Akun tidak dianggap siap menggunakan fitur personal jika profil wajib belum tersedia.
- Error Auth tidak boleh membocorkan informasi sensitif.

### 6.2 Authorization and Data Access

- Semua akses tabel yang terekspos mengikuti RLS dan SQL privileges.
- Katalog read hanya authenticated users; write hanya Admin.
- Profil hanya dapat dibaca pemilik.
- Playlist, favorites, dan play_history owner-only.
- Admin tidak otomatis memperoleh akses ke data personal.
- User tidak boleh mengubah role sendiri.
- Service role key tidak boleh masuk APK, repository publik, atau konfigurasi client.
- Pengujian harus dilakukan langsung melalui API/DB access path, tidak hanya dari UI.

### 6.3 Input and Data Integrity

- Constraint PK, UNIQUE, CHECK, NOT NULL, FK, dan composite FK harus menjadi enforcement database.
- Input client divalidasi di UI untuk usability dan tetap divalidasi di sisi tepercaya.
- Display name mengikuti D-16.
- File mengikuti allowlist MIME, ekstensi, signature/content, dan size limit D-06/D-07.
- Data ownership tidak boleh dipercaya hanya dari user_id yang dikirim client.

### 6.4 Secrets and Repository Hygiene

- Tidak ada secret, password, service role key, access token, refresh token, atau Signed URL permanen dalam Git.
- Environment/config files yang memuat secret harus diabaikan dan tidak dilacak.
- Contoh konfigurasi harus memakai placeholder yang tidak dapat dipakai untuk autentikasi.
- Jika secret terlanjur ter-commit, perlakukan sebagai insiden: rotasi/revoke melalui prosedur berwenang dan audit repository; menghapus file pada commit berikutnya saja tidak cukup.
- Review diff sebelum commit dan PR.

## 7. Reliability and Operational Readiness

### 7.1 Database and Migrations

- Migration disimpan dan diberi versi di repository.
- Migration direview sebelum diterapkan.
- Perubahan schema dilakukan melalui forward-fix sesuai D-26; jangan melakukan perubahan manual yang tidak terdokumentasi.
- Setiap migration memiliki precondition, perubahan, postcondition, dan verification query/test.
- Backup harus diverifikasi sebelum perubahan berisiko.
- Jangan menganggap migration berhasil hanya dari output tool; verifikasi schema dan constraints setelah eksekusi.

### 7.2 Backup and Restore

Bukti T-12C yang tersedia hanya mencakup backup public schema dan validasi restore lokal untuk archive yang berisi tabel albums dan songs tanpa row data. Ini bukan full Supabase backup dan belum membuktikan restore dataset non-empty, Auth, Storage configuration/objects, project settings, atau layanan Supabase lainnya.

Sebelum perubahan produksi/berisiko:
- Tentukan backup scope dan keterbatasannya.
- Simpan backup di lokasi privat dengan akses terbatas.
- Verifikasi integritas archive/checksum dan isi archive.
- Lakukan restore test sesuai scope yang dinyatakan.
- Dokumentasikan hasil, kegagalan, dan recovery decision.
- Jangan menghapus atau mengganti backup lama tanpa persetujuan.

### 7.3 Error Handling and Observability

- Client menampilkan pesan yang dapat dipahami tanpa mengekspos detail internal.
- Log tidak boleh berisi credential, token, Signed URL, atau data personal yang tidak diperlukan.
- Kegagalan Auth, database, Storage, dan jaringan harus dapat dibedakan untuk diagnosis.
- Retry hanya dilakukan untuk operasi yang aman diulang atau memiliki idempotency strategy.
- Operasi upload dan update reference harus menangani partial failure.
- Observability dan retention log harus mematuhi batas privasi dan kebutuhan MVP.

### 7.4 External Metadata Service

- MusicBrainz bukan database utama lagu dan bukan sumber audio streaming.
- Rate limit minimal 1,1 detik antar-request harus terpusat, tanpa concurrent request yang melanggar aturan.
- User-Agent harus mengidentifikasi Melody dan versi.
- HTTP 503 memakai exponential backoff dan jitter.
- Hasil lookup menggunakan caching.
- Mekanisme service, cache TTL, retry limit, dan ownership proses masih memerlukan keputusan sebelum implementasi.

## 8. Performance Readiness

Target D-14:

| Komponen | Target |
|---|---:|
| Database query sederhana | P95 ≤ 300 ms |
| API read | P95 ≤ 1.000 ms |
| API write | P95 ≤ 1.500 ms |
| API error rate | < 1% |
| Virtual users | 20 |

Target tersebut adalah acceptance target, bukan hasil aktual.

### 8.1 Benchmark Evidence Required

Setiap laporan benchmark harus mencatat:
- Dataset dan volume data.
- Endpoint/operasi yang diuji.
- Konfigurasi environment dan database.
- Kondisi jaringan dan lokasi pengujian.
- Durasi pengujian.
- Jumlah request dan concurrency/virtual users.
- P50/P95 bila tersedia; P95 wajib untuk target D-14.
- Error rate dan jenis error.
- Warm-up, cache condition, serta tool/version pengujian.
- Hasil per endpoint dan kesimpulan terhadap target.

### 8.2 Query and Index Readiness

- Pertahankan PK/UNIQUE dan index yang memang menjadi bagian constraint.
- Index tambahan hanya berdasarkan query aktual, pola penggunaan, dan pengukuran sesuai D-04/D-21/D-23.
- Catat query plan dan pengukuran sebelum mengusulkan index tambahan.
- Jangan membuat index hanya karena suatu kolom adalah FK.
- Jangan menyatakan target performa tercapai tanpa benchmark yang dapat diulang.

### 8.3 Performance Test Boundaries

- Pengujian harus menggunakan development environment dan dataset uji yang disetujui.
- Jangan membebani project atau layanan di luar batas yang disepakati.
- Pisahkan latensi database dari latensi API/network.
- Catat keterbatasan Supabase Free plan dan konfigurasi yang digunakan.
- Optimasi tidak boleh mengubah behavior requirement atau memperluas scope tanpa persetujuan.

## 9. Cross-Component Integration Test Matrix

| Area | Skenario minimum | Bukti yang dibutuhkan |
|---|---|---|
| Auth | Signup valid, email confirmation, signin, signout, password reset | Test result dan state Auth tanpa membocorkan credential |
| Profile | Profil terbentuk dengan Auth ID sama; role user; invalid display_name ditolak | Row verification dan negative test |
| Catalog | Authenticated read; non-admin write ditolak; Admin write sesuai constraint | API response dan DB verification |
| Relational integrity | Composite FK, SET NULL album_id, deletion restrictions | Constraint test |
| RLS | Owner/non-owner, Admin/non-Admin, anonymous/authenticated | Positive dan negative API tests |
| Playlist | Ownership playlist dan child playlist_songs | Cross-user access tests |
| Favorites | Owner-only read/write/delete | API tests |
| Play History | Owner-only, no client delete/update, D-13 threshold | Playback/session tests |
| Storage | Private audio, public artwork, Admin-only writes, invalid file rejection | Storage API tests |
| MusicBrainz | Rate limit, User-Agent, 503 backoff, cache | Request timing/log evidence |
| Backup/restore | Archive integrity dan restore sesuai scope | Checksum, restore log, row/schema verification |
| Performance | Query/API targets D-14 dengan 20 virtual users | Reproducible benchmark report |

## 10. Implementation Readiness Gates

Tidak ada tahap implementasi yang boleh dimulai hanya karena dokumen readiness ini dibuat.

### Gate A — Design acceptance
- Baseline SRS dan desain telah disepakati.
- PR desain yang relevan telah direview.
- TBD yang mempengaruhi task telah diselesaikan atau dikecualikan secara eksplisit.
- Scope dan acceptance criteria task implementasi disetujui.

### Gate B — Change preparation
- Task menyebut file/migration/configuration yang akan berubah.
- Branch dan PR dibuat sesuai Git governance.
- Backup/recovery plan sesuai risiko perubahan.
- Secrets dan environment dipastikan aman.
- Test plan dan rollback/forward-fix plan tersedia.

### Gate C — Implementation verification
- Diff/commit dapat diperiksa di GitHub.
- Migration dan policy telah direview.
- Positive dan negative tests lulus.
- Live Supabase state diverifikasi setelah perubahan yang diizinkan.
- Tidak ada regresi terhadap SRS atau keputusan baseline.

### Gate D — PM review and owner acceptance
- Bukti implementasi tersedia.
- Acceptance criteria tiap task dipenuhi.
- Temuan yang belum selesai dicatat.
- PM memberi rekomendasi; Project Owner memberi keputusan akhir.
- Tidak menyatakan selesai hanya berdasarkan laporan implementer.

## 11. Known Readiness Gaps

| ID | Gap | Dampak |
|---|---|---|
| I-01 | Dokumentasi status penerimaan desain dan GitHub PR state perlu dipantau terpisah; T-12D–T-12I telah diterima Project Owner sebagai baseline dokumentasi pada 29 December 2026 | Acceptance desain tercatat; merge PR dan implementasi tetap memerlukan otorisasi terpisah |
| I-02 | Beberapa TBD Auth/profile provisioning belum selesai | Trigger/function belum siap diimplementasikan |
| I-03 | Admin role helper dan SQL privilege model RLS belum diputuskan | Policy Admin belum siap dibuat |
| I-04 | Storage bucket names dan Signed URL expiry/refresh belum diputuskan | Storage client flow belum final |
| I-05 | MusicBrainz centralized rate-limit implementation/cache TTL belum ditentukan | Integrasi eksternal belum siap |
| I-06 | Benchmark dataset, endpoint, durasi, dan tooling belum difinalkan | Performa belum dapat dinilai |
| I-07 | T-12C restore evidence belum mencakup non-empty data dan full Supabase services | Recovery coverage masih terbatas |
| I-08 | Kontrak operasi Android–Supabase per fitur belum disusun seluruhnya | Integrasi client belum dapat dianggap siap |
| I-09 | Prosedur Admin pertama dan secret handling operational runbook belum difinalkan | Operasi administratif perlu kontrol tambahan |
| I-10 | Play History trusted recording enforcement belum dirinci | D-13 belum siap diterapkan hanya dengan RLS |

## 12. Acceptance Criteria T-12I

- [ ] Arsitektur integrasi Android–Supabase dan tanggung jawab tiap layer terdokumentasi.
- [ ] Tidak ada endpoint atau service baru yang diasumsikan tanpa persetujuan.
- [ ] Security requirements Auth, role, RLS, secrets, dan input validation tercakup.
- [ ] Migration, backup, restore, forward-fix, dan verification boundaries tercakup.
- [ ] Storage dan MusicBrainz integration constraints tercakup.
- [ ] Target performa D-14 dicatat dengan benar sebagai target, bukan hasil aktual.
- [ ] Benchmark evidence requirements dan cross-component test matrix tersedia.
- [ ] Implementation readiness gates dan known gaps tercatat.
- [ ] Batas scope dan otorisasi jelas.
- [ ] Tidak ada source code, SQL, migration, konfigurasi Supabase, data, atau deployment dibuat/diubah.

## 13. PM Disposition and Authorization Boundary

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026). Unresolved TBDs and implementation gates remain; acceptance does not authorize implementation.

T-12I merupakan konsolidasi kesiapan dan bahan perencanaan. Dokumen ini tidak menyatakan backend siap produksi, tidak menyatakan integrasi telah berhasil, dan tidak memberi izin implementasi. Setiap implementasi harus dipecah menjadi task spesifik dengan scope, file/migration target, test plan, acceptance criteria, dan persetujuan Project Owner.

## 14. Riwayat Dokumen

| Versi | Keterangan |
|---|---|
| v0.1 | Draft awal backend integration, security, dan performance readiness untuk review Project Owner |


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.


## D-20-R1 Workflow Clarification

The active D-20 decision is D-20-R1 as recorded in the Project Owner-approved T-12B-R6 amendment: use the existing `melody-development` Supabase Cloud project on the Free Plan, with one Cloud project for development, no new project, and no Supabase Branching. The workflow accepts that development has no physical isolation from production. This does not establish the identity or configuration of any production project. Verify the selected target before every remote operation. Every remote change requires a bounded task and explicit Project Owner approval. D-24, D-25, D-26, and D-28 remain unchanged by this amendment.
