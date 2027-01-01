
# T-15G — MusicBrainz Integration Test Matrix

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-15G — MusicBrainz Integration  
**Revision:** R2 — Documentation Reconciliation  
**Baseline:** Melody SRS v0.1 (LOCKED)  
**Related Requirements:** FR-103, FR-104, FR-105  
**Related Decision:** D-11 — MusicBrainz Rate Limiting  
**Status:** DRAFT — PENDING PM REVIEW

---

## 1. Purpose

Dokumen ini mendefinisikan skenario pengujian integrasi
MusicBrainz.

Dokumen ini merupakan test specification dan bukan
bukti bahwa pengujian telah dilaksanakan.

Setiap test hanya dapat dinyatakan PASS apabila
hasil aktual dan bukti pengujian tersedia.

## 2. Test Environment

### 2.1 Primary Development Environment

- Supabase Cloud project: melody-development.
- Supabase Free Plan.
- Supabase Dashboard untuk administrasi database.
- Ktor local development service.
- Visual Studio Code.
- Android Studio.
- Android emulator atau perangkat fisik.
- Koneksi internet untuk MusicBrainz Public API.

### 2.2 Isolated Test Environment

Local PostgreSQL dapat digunakan untuk pengujian
terisolasi apabila diperlukan.

Local PostgreSQL bukan database utama Melody.

Pengujian yang menggunakan local PostgreSQL tidak
membuktikan integrasi aktual dengan Supabase Cloud.

### 2.3 Environment Evidence

Sebelum pengujian, catat:

- tanggal dan waktu;
- versi Kotlin;
- versi JDK;
- versi Ktor;
- versi dependency;
- versi PostgreSQL jika digunakan;
- target environment;
- konfigurasi jaringan;
- versi aplikasi;
- commit atau working-tree reference jika tersedia.

Jangan mencatat credential atau token rahasia.

## 3. Test Status Definitions

| Status | Meaning |
|---|---|
| NOT RUN | Belum dijalankan |
| PASS | Berhasil dan bukti tersedia |
| FAIL | Hasil aktual tidak sesuai |
| BLOCKED | Tidak dapat diuji karena dependency |
| NOT APPLICABLE | Tidak relevan dengan environment |

Status awal seluruh test adalah NOT RUN.

## 4. Search Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-SEARCH-01 | Search Artist dengan query valid | Kandidat Artist dikembalikan |
| MB-SEARCH-02 | Search Release dengan query valid | Kandidat Release dikembalikan |
| MB-SEARCH-03 | Search Recording dengan query valid | Kandidat Recording dikembalikan |
| MB-SEARCH-04 | Search query dengan Unicode | Query diproses dengan benar |
| MB-SEARCH-05 | Search query dengan spasi tambahan | Input dinormalisasi |
| MB-SEARCH-06 | Search tanpa hasil | Empty response |
| MB-SEARCH-07 | Search dengan banyak hasil | Hasil diproses tanpa crash |
| MB-SEARCH-08 | Search entity type tidak didukung | Request ditolak |
| MB-SEARCH-09 | Search dengan karakter khusus | URL encoding benar |
| MB-SEARCH-10 | Search ketika upstream tidak tersedia | Error ditangani |

## 5. MBID Lookup Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-ID-01 | Lookup Artist dengan MBID valid | Detail Artist dikembalikan |
| MB-ID-02 | Lookup Release dengan MBID valid | Detail Release dikembalikan |
| MB-ID-03 | Lookup Recording dengan MBID valid | Detail Recording dikembalikan |
| MB-ID-04 | MBID bukan UUID valid | Request ditolak |
| MB-ID-05 | MBID kosong | Request ditolak |
| MB-ID-06 | MBID tidak ditemukan | Not-found result ditangani |
| MB-ID-07 | Entity type tidak sesuai | Request ditolak |
| MB-ID-08 | Lookup dengan karakter path berbahaya | Path traversal dicegah |

## 6. Input Validation Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-VAL-01 | entity_type tidak diberikan | Request ditolak |
| MB-VAL-02 | entity_type tidak dikenal | Request ditolak |
| MB-VAL-03 | Query kosong tanpa MBID | Request ditolak |
| MB-VAL-04 | Query hanya whitespace | Request ditolak |
| MB-VAL-05 | Query melebihi 200 karakter | Request ditolak |
| MB-VAL-06 | Query dan external_id bersamaan | Request ditolak |
| MB-VAL-07 | MBID tidak valid | Request ditolak |
| MB-VAL-08 | JSON malformed | Bad request |
| MB-VAL-09 | Content-Type tidak sesuai | Request ditolak |
| MB-VAL-10 | Input Unicode valid | Input diterima dengan aman |

## 7. JSON and DTO Tests

### Artist DTO

| ID | Scenario | Expected Result |
|---|---|---|
| MB-DTO-A01 | Artist mempunyai MBID dan nama | Kedua field dipetakan |
| MB-DTO-A02 | Disambiguation tidak tersedia | Null atau omitted |
| MB-DTO-A03 | Country tidak tersedia | Null atau omitted |
| MB-DTO-A04 | Type tidak tersedia | Null atau omitted |
| MB-DTO-A05 | Score tidak tersedia | Tidak menyebabkan crash |

### Release DTO

| ID | Scenario | Expected Result |
|---|---|---|
| MB-DTO-R01 | Release mempunyai MBID dan title | Field dipetakan |
| MB-DTO-R02 | Date tidak tersedia | Optional field ditangani |
| MB-DTO-R03 | Country tidak tersedia | Optional field ditangani |
| MB-DTO-R04 | Barcode tidak tersedia | Optional field ditangani |
| MB-DTO-R05 | Artist credits tersedia | Hubungan dipetakan |
| MB-DTO-R06 | Artist credits kosong | Parsing tetap berhasil |

### Recording DTO

| ID | Scenario | Expected Result |
|---|---|---|
| MB-DTO-C01 | Recording mempunyai MBID dan title | Field dipetakan |
| MB-DTO-C02 | Length tersedia | Nilai dipetakan |
| MB-DTO-C03 | Length tidak tersedia | Optional field ditangani |
| MB-DTO-C04 | Artist credits tersedia | Hubungan dipetakan |
| MB-DTO-C05 | Releases tersedia | Hubungan dipetakan |
| MB-DTO-C06 | Optional field tidak tersedia | Parsing tetap berhasil |

### General JSON

| ID | Scenario | Expected Result |
|---|---|---|
| MB-JSON-01 | JSON valid | Parsing berhasil |
| MB-JSON-02 | JSON rusak | Parsing error ditangani |
| MB-JSON-03 | JSON kosong | Error atau empty sesuai kontrak |
| MB-JSON-04 | Unknown optional field | Tidak menyebabkan crash |
| MB-JSON-05 | Unexpected entity type | Ditolak atau ditangani |
| MB-JSON-06 | Unicode response | Data ditampilkan benar |

## 8. Application State Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-STATE-01 | Request dimulai | Loading |
| MB-STATE-02 | Hasil kosong | Empty |
| MB-STATE-03 | Hasil tersedia | Success |
| MB-STATE-04 | Network error | Error |
| MB-STATE-05 | Authentication gagal | Unauthorized |
| MB-STATE-06 | Admin tidak memiliki izin | Forbidden |
| MB-STATE-07 | Request dibatalkan | Cancellation ditangani |
| MB-STATE-08 | Error upstream | Error tidak disamakan dengan Empty |

## 9. Cache Tests

Required TTL: 24 hours.

| ID | Scenario | Expected Result |
|---|---|---|
| MB-CACHE-01 | Cache key belum tersedia | Cache miss |
| MB-CACHE-02 | Cache valid tersedia | Cache hit |
| MB-CACHE-03 | Cache melewati TTL | Cache miss |
| MB-CACHE-04 | Query sama dan entity sama | Cache key konsisten |
| MB-CACHE-05 | Entity type berbeda | Cache key berbeda |
| MB-CACHE-06 | MBID berbeda | Cache key berbeda |
| MB-CACHE-07 | Upstream gagal | Error tidak disimpan sebagai hasil valid |
| MB-CACHE-08 | Cache hit | Tidak ada upstream request |
| MB-CACHE-09 | Cache expired | Data lama tidak dianggap valid |
| MB-CACHE-10 | Ktor restart | Perilaku sesuai strategi persistence yang disetujui |

Cache test harus mencatat apakah implementasi
menggunakan in-memory atau persistent storage.

In-memory cache tidak boleh dinyatakan tahan restart.

## 10. Queue and Rate Limiting Tests

Reference: D-11.

Minimum interval: 1,100 milliseconds.

| ID | Scenario | Expected Result |
|---|---|---|
| MB-RATE-01 | Satu request masuk | Request diproses |
| MB-RATE-02 | Dua request berurutan | Interval minimal 1,100 ms |
| MB-RATE-03 | Banyak request bersamaan | Request terkoordinasi |
| MB-RATE-04 | Request datang terlalu cepat | Request menunggu |
| MB-RATE-05 | Cache hit | Tidak mengirim upstream request |
| MB-RATE-06 | Retry dilakukan | Tetap melewati rate limiter |
| MB-RATE-07 | Queue mengalami error | Error dapat diamati |
| MB-RATE-08 | Ktor restart | Dampak terhadap queue dicatat |
| MB-RATE-09 | Dua instance Ktor | Tidak boleh mengklaim global coordination tanpa bukti |
| MB-RATE-10 | Worker gagal | Tidak boleh diam-diam melewati rate limit |

Pengujian satu instance hanya membuktikan koordinasi
dalam instance tersebut.

Pengujian lintas instance membutuhkan shared
coordination mechanism yang telah disetujui.

## 11. Retry Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-RETRY-01 | Upstream HTTP 503 | Retry sesuai kebijakan |
| MB-RETRY-02 | HTTP 503 berulang | Exponential backoff |
| MB-RETRY-03 | Jitter aktif | Delay bervariasi |
| MB-RETRY-04 | Retry limit tercapai | Terminal error |
| MB-RETRY-05 | Retry request | Tetap melalui rate limiter |
| MB-RETRY-06 | Upstream kembali normal | Request dapat berhasil |
| MB-RETRY-07 | HTTP 400 | Tidak retry secara membabi buta |
| MB-RETRY-08 | HTTP 429 dengan Retry-After | Header diproses |
| MB-RETRY-09 | HTTP 429 tanpa Retry-After | Kebijakan fallback diterapkan |
| MB-RETRY-10 | Network timeout | Sesuai retry policy yang disetujui |

Parameter final retry harus dicatat sebelum hasil
pengujian dinyatakan accepted.

## 12. User-Agent Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-UA-01 | Request MusicBrainz dikirim | User-Agent tersedia |
| MB-UA-02 | User-Agent kosong | Request tidak boleh diteruskan |
| MB-UA-03 | Version berubah | Identitas versi diperbarui |
| MB-UA-04 | Contact belum diverifikasi | Production use belum disetujui |
| MB-UA-05 | User-Agent tidak sesuai format | Validasi gagal |

## 13. Authentication and Authorization Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-AUTH-01 | JWT valid | Identitas dapat diverifikasi |
| MB-AUTH-02 | JWT expired | Unauthorized |
| MB-AUTH-03 | JWT malformed | Unauthorized |
| MB-AUTH-04 | Signature tidak valid | Unauthorized |
| MB-AUTH-05 | Issuer tidak sesuai | Unauthorized |
| MB-AUTH-06 | Audience tidak sesuai | Unauthorized |
| MB-AUTH-07 | User authenticated bukan Admin | Forbidden |
| MB-AUTH-08 | Admin role diverifikasi dari sumber tepercaya | Authorized |
| MB-AUTH-09 | Client mengirim role=admin palsu | Ditolak |
| MB-AUTH-10 | Token tidak tersedia | Unauthorized |

Pengujian ini hanya dapat dijalankan secara aktual
setelah integrasi JWT dan trusted Admin role verification
diimplementasikan.

Mock authentication hanya boleh digunakan untuk
isolated unit testing dan tidak membuktikan keamanan
integrasi aktual.

## 14. Admin Review Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-ADMIN-01 | Admin menerima kandidat | Kandidat ditampilkan |
| MB-ADMIN-02 | Admin menyetujui kandidat | Dapat diteruskan ke katalog |
| MB-ADMIN-03 | Admin menolak kandidat | Tidak dimasukkan |
| MB-ADMIN-04 | Kandidat belum direview | Tidak otomatis masuk katalog |
| MB-ADMIN-05 | User biasa mencoba review | Ditolak |
| MB-ADMIN-06 | Kandidat duplikat | Ditangani sesuai aturan katalog |
| MB-ADMIN-07 | Katalog gagal menyimpan kandidat | Error ditampilkan |
| MB-ADMIN-08 | External metadata diterima | Tidak dianggap sebagai audio file |

## 15. Security Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-SEC-01 | APK diperiksa untuk DB credential | Tidak ditemukan |
| MB-SEC-02 | APK diperiksa untuk Service Role Key | Tidak ditemukan |
| MB-SEC-03 | Repository diperiksa untuk secret | Tidak ada secret terpublikasi |
| MB-SEC-04 | Invalid input dikirim | Ditolak |
| MB-SEC-05 | Error terjadi | Tidak membocorkan stack trace |
| MB-SEC-06 | Request tanpa JWT | Ditolak |
| MB-SEC-07 | Fake Admin role dikirim | Ditolak |
| MB-SEC-08 | HTTP non-TLS digunakan di produksi | Tidak diterima |
| MB-SEC-09 | Sensitive data masuk log | Tidak boleh terjadi |
| MB-SEC-10 | Request path berbahaya | Ditolak |

## 16. Network and Local Development Tests

| ID | Scenario | Expected Result |
|---|---|---|
| MB-NET-01 | Ktor dijalankan lokal | Service dapat diakses sesuai konfigurasi |
| MB-NET-02 | Android emulator mengakses Ktor | Host address benar |
| MB-NET-03 | Physical device mengakses Ktor | Jaringan dapat menjangkau host |
| MB-NET-04 | Ktor tidak aktif | Error koneksi ditampilkan |
| MB-NET-05 | Ktor port tidak tersedia | Startup failure ditangani |
| MB-NET-06 | Production menggunakan koneksi HTTP | Tidak diterima |

## 17. Evidence Requirements

Setiap test harus mencatat:

1. Test ID.
2. Environment.
3. Date and time.
4. Test input.
5. Expected result.
6. Actual result.
7. PASS, FAIL, BLOCKED, atau NOT RUN.
8. Log atau screenshot.
9. Build/version reference.
10. Reviewer notes.

Test tidak boleh dinyatakan PASS hanya karena
kode test berhasil dikompilasi.

## 18. Acceptance Criteria

T-15G dapat diajukan untuk acceptance apabila:

- Seluruh kategori relevan telah diuji.
- Search Artist, Release, Recording berjalan.
- MBID lookup berjalan.
- DTO dan JSON mapping benar.
- Input validation berjalan.
- Application states berjalan.
- Cache TTL 24 jam terbukti.
- Centralized rate limiting minimal 1.1 detik terbukti.
- Queue behavior diuji.
- Retry 503 dan 429 diuji.
- User-Agent diverifikasi.
- Supabase JWT dan Admin authorization diuji.
- Admin review tidak otomatis menulis katalog.
- Tidak ada credential dalam APK.
- Bukti pengujian tersedia.
- SRS v0.1 dan keputusan resmi tidak dilanggar.

## 19. Review Status

**Document:** T-15G MusicBrainz Integration Test Matrix  
**Revision:** R2  
**Status:** DRAFT — PENDING PM REVIEW  
**Baseline:** Melody SRS v0.1 LOCKED  
**Project Owner:** User  
**Project Manager:** AI Project Manager
