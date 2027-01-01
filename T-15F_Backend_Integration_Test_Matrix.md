
# T-15F — Backend Integration Test Matrix

Project: Melody
Baseline: SRS Melody v0.1
Task: T-15F — Backend Integration Contract
Status: DRAFT — PENDING REVIEW

## 1. Purpose

Dokumen ini digunakan untuk memetakan pengujian integrasi
backend Melody terhadap ketentuan SRS v0.1 dan keputusan
teknis backend yang telah disetujui.

Dokumen ini merupakan test specification.
Dokumen ini bukan bukti bahwa pengujian telah dijalankan.

## 2. Test Environment

Pengujian dilakukan pada lingkungan lokal atau disposable
environment yang telah disiapkan khusus untuk pengujian.

Ketentuan:

- Tidak menggunakan Supabase Cloud production.
- Tidak melakukan perubahan terhadap database yang tidak
  ditetapkan sebagai lingkungan pengujian.
- Tidak menggunakan Service Role Key pada aplikasi Android.
- Tidak mengubah migration yang telah diterima.
- Tidak menghapus data existing untuk keperluan pengujian.

Environment, versi PostgreSQL, Supabase CLI, dan konfigurasi
pengujian harus dicatat sebelum test dijalankan.

## 3. Authentication Tests

| ID | Scenario | Expected Result |
|---|---|---|
| AUTH-01 | Register dengan data valid | Registration diterima |
| AUTH-02 | Register tanpa display_name | Ditolak |
| AUTH-03 | Register dengan display_name kurang dari 3 karakter | Ditolak |
| AUTH-04 | Register dengan display_name lebih dari 50 karakter | Ditolak |
| AUTH-05 | Signup mencoba menentukan role admin | Role tetap user |
| AUTH-06 | Login dengan credential valid | Session diperoleh |
| AUTH-07 | Login dengan credential salah | Authentication gagal |
| AUTH-08 | Email belum diverifikasi | Status verifikasi tetap belum selesai |
| AUTH-09 | Password recovery | Alur recovery Supabase Auth digunakan |
| AUTH-10 | Refresh session | Session diperbarui sesuai mekanisme Auth |

## 4. Profile Tests

| ID | Scenario | Expected Result |
|---|---|---|
| PROF-01 | User membaca profil sendiri | Berhasil |
| PROF-02 | User membaca profil user lain | Ditolak |
| PROF-03 | User memperbarui display_name | Berhasil |
| PROF-04 | User memperbarui avatar | Berhasil |
| PROF-05 | User mencoba mengubah role | Ditolak |
| PROF-06 | User mencoba mengubah id | Ditolak |
| PROF-07 | User mencoba mengubah created_at | Ditolak |

## 5. Catalog Tests

| ID | Scenario | Expected Result |
|---|---|---|
| CAT-01 | Authenticated user membaca songs | Berhasil |
| CAT-02 | Authenticated user membaca artists | Berhasil |
| CAT-03 | Authenticated user membaca albums | Berhasil |
| CAT-04 | Authenticated user membaca genres | Berhasil |
| CAT-05 | User biasa menambahkan song | Ditolak |
| CAT-06 | User biasa memperbarui album | Ditolak |
| CAT-07 | User biasa menghapus artist | Ditolak |
| CAT-08 | Admin mengelola katalog | Diizinkan sesuai policy |

## 6. Playlist Tests

| ID | Scenario | Expected Result |
|---|---|---|
| PLAY-01 | User membuat playlist | Berhasil |
| PLAY-02 | User membaca playlist sendiri | Berhasil |
| PLAY-03 | User membaca playlist orang lain | Ditolak |
| PLAY-04 | User memperbarui playlist sendiri | Berhasil |
| PLAY-05 | User menghapus playlist sendiri | Berhasil |
| PLAY-06 | Playlist kosong | Diperbolehkan |
| PLAY-07 | User menambahkan song ke playlist | Berhasil |
| PLAY-08 | User menambahkan song duplikat | Ditolak |
| PLAY-09 | User mengubah playlist milik orang lain | Ditolak |
| PLAY-10 | User mengubah posisi song | Hanya jika memiliki playlist |

## 7. Favorites Tests

| ID | Scenario | Expected Result |
|---|---|---|
| FAV-01 | User menambahkan favorite | Berhasil |
| FAV-02 | User membaca favorites sendiri | Berhasil |
| FAV-03 | User membaca favorites orang lain | Ditolak |
| FAV-04 | User menghapus favorite sendiri | Berhasil |
| FAV-05 | User menambahkan favorite duplikat | Ditolak |
| FAV-06 | User memperbarui favorite | Tidak tersedia |

## 8. Play History Tests

| ID | Scenario | Expected Result |
|---|---|---|
| HIST-01 | User membaca history sendiri | Berhasil |
| HIST-02 | User membaca history orang lain | Ditolak |
| HIST-03 | User menghapus history individual | Ditolak |
| HIST-04 | Playback memenuhi threshold | Maksimal satu record per sesi |
| HIST-05 | Playback berhenti sebelum threshold | Tidak membuat record |
| HIST-06 | Playback dalam kondisi pause | Waktu pause tidak dihitung |
| HIST-07 | Playback dalam kondisi buffering | Waktu buffering tidak dihitung |
| HIST-08 | Seek melewati threshold | Tidak dianggap sebagai playback aktual |
| HIST-09 | Replay pada sesi baru | Record baru dapat dibuat setelah threshold |

Threshold mengikuti D-13:

T = min(30.000 ms, 50% × D)

Pengujian threshold memerlukan bukti implementasi playback
yang terpercaya. RLS saja tidak membuktikan aturan tersebut.

## 9. Storage Tests

| ID | Scenario | Expected Result |
|---|---|---|
| STOR-01 | Authenticated user membaca catalog audio | Diizinkan |
| STOR-02 | Anonymous user membaca catalog audio | Ditolak |
| STOR-03 | User biasa upload audio | Ditolak |
| STOR-04 | Admin upload audio | Diizinkan |
| STOR-05 | Admin upload artwork | Diizinkan |
| STOR-06 | Admin upload artist image | Diizinkan |
| STOR-07 | User biasa mengubah artwork | Ditolak |
| STOR-08 | User biasa menghapus artist image | Ditolak |
| STOR-09 | Public membaca public artwork URL | Diizinkan |
| STOR-10 | File melebihi batas kategori | Ditolak |

Pengujian upload harus memverifikasi ukuran, MIME type,
ekstensi, dan isi file sesuai D-06 dan D-07.

## 10. Authorization Tests

Setiap test otorisasi harus menggunakan minimal dua
identitas pengujian:

- User A
- User B

Jika pengujian Admin diperlukan, gunakan identitas Admin
khusus pada disposable environment.

Test harus membuktikan bahwa akses User A tidak dapat
digunakan untuk membaca atau mengubah data User B.

## 11. Error Handling Tests

| ID | Scenario | Expected Result |
|---|---|---|
| ERR-01 | Request tanpa token | Unauthorized |
| ERR-02 | Token tidak valid | Authentication gagal |
| ERR-03 | User tidak memiliki izin | Forbidden atau respons penolakan yang sesuai |
| ERR-04 | Resource tidak ditemukan | Not found atau respons kosong sesuai operasi |
| ERR-05 | Input tidak valid | Validation error |
| ERR-06 | Network tidak tersedia | Aplikasi menerima kegagalan jaringan |
| ERR-07 | Server mengalami error | Error ditangani tanpa membocorkan informasi sensitif |

Status dan payload aktual harus diverifikasi terhadap
respons Supabase yang digunakan.

## 12. Evidence Requirements

Setiap test yang dijalankan harus memiliki:

1. Test ID.
2. Environment.
3. Identitas role yang digunakan.
4. Input atau request.
5. Expected result.
6. Actual result.
7. PASS atau FAIL.
8. Bukti output atau log yang relevan.
9. Catatan jika terdapat keterbatasan pengujian.

Jangan mengisi hasil PASS sebelum test benar-benar dijalankan.

## 13. Acceptance Criteria

Matriks ini dapat diterima apabila:

- Seluruh test memiliki hubungan dengan requirement.
- Tidak ada fitur baru yang diperkenalkan.
- Seluruh aturan RLS T-15D tercakup.
- Aturan Storage D-05 sampai D-09 tercakup.
- Aturan Play History D-12 dan D-13 tercakup.
- TBD tetap ditandai.
- Tidak ada klaim hasil test tanpa bukti.

## 14. Review Status

Status: DRAFT — PENDING PM REVIEW

Task: T-15F
Reviewer: AI Project Manager
Project Owner: User

## Package 2 executed verification addendum

This section records actual evidence and supersedes older Storage test plans/status claims above.

| Coverage | Evidence / environment |
|---|---|
| MIME, extension, full decode, corruption, size and unsafe filename checks | StorageTest: generated images, silent PCM WAV, synthetic silent MP3 frames and fixed 1-pixel WebP fixture; no real music |
| Upload/replacement/orphans/error recovery and signed refresh | StorageLifecycleTest with fake catalog/Storage transport |
| JWT-protected upload/refresh endpoints and public artwork URL | StorageHttpTest, Ktor test host with RSA fixture keys |
| Real standard/TUS HTTP requests, 6 MiB chunks, HEAD resume, signing payload, recursive listing | StorageTransportTest and StorageStandardTransportTest, loopback HTTP mock; not Supabase Storage |
| Reference update, normal-user denial, stale CAS and concurrent CAS | StorageJdbcTest, real restricted database role on disposable PostgreSQL 17.12 |
| Buckets, anon denial, authenticated download, direct signing/write bypass denial, role isolation, bucket/policy/role collision refusal | storage_policies.sql and disposable harness; managed schema and operation helper are explicit compatibility fixtures |
| Foundation/Auth/Play History and existing HTTP/JWT behavior | Existing harnesses rerun; Owner's pending RLS test edits preserved |

Run `RUN_STORAGE_INTEGRATION=1 bash scripts/test-storage-policies.sh` for Storage SQL, mock HTTP, decoder and JDBC tests. This always creates a disposable cluster; caller-supplied DATABASE_URL cannot redirect it to an existing DB. A separate `RUN_KTOR_INTEGRATION=1 bash scripts/test-rls-privileges.sh` runs Play History JDBC tests. Each respective JDBC test is skipped when its fixture URL is absent. Actual totals, failures repaired, and limits are in `docs/T-15_PACKAGE_2_IMPLEMENTATION_REPORT.md`.

Cloud tests (public image delivery/CDN, real TUS, live signed URL expiry, actual managed-helper dispatch and server credential) remain NOT VERIFIED. Android integration, upload avatar, physical deletion and automatic orphan cleanup are not implemented in this package.
