# T-15D-R2 — Database Implementation Design

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-15D — Play History Trusted Recording  
**Document Type:** Database Implementation Design  
**Version:** 1.0  
**Status:** DRAFT — PENDING OWNER APPROVAL  
**Baseline:** T-15D-R1 — Play History Trusted Recording Amendment

---

## 1. Purpose

Dokumen ini menerjemahkan desain trusted recording pada T-15D-R1 menjadi rancangan implementasi database yang lebih spesifik.

Dokumen ini menjadi acuan untuk penyusunan migration, database function, role privileges, RLS policies, dan pengujian keamanan.

Dokumen ini belum memberikan otorisasi untuk menjalankan migration atau mengubah database remote.

## 2. Design Principles

Implementasi harus mengikuti prinsip berikut:

1. Android tidak memiliki akses langsung untuk memasukkan Play History.
2. Ktor memverifikasi Supabase JWT sebelum meminta pencatatan.
3. `user_id` berasal dari verified JWT subject.
4. Ktor menggunakan dedicated database login role.
5. Database login role hanya dapat menjalankan trusted recording function.
6. Trusted function dimiliki dedicated `NOLOGIN` role.
7. Database menghasilkan `id` dan `played_at`.
8. `session_id` unik secara global untuk seluruh nilai non-NULL.
9. Request berulang dengan identitas dan lagu yang sama harus idempotent.
10. Record historis dengan `session_id` NULL tetap dipertahankan.

## 3. Target Database Structure

### 3.1 Table

Target tabel tetap:

`public.play_history`

Kolom yang direncanakan:

| Column | Type | Nullability | Default |
|---|---|---|---|
| id | UUID | NOT NULL | gen_random_uuid() |
| user_id | UUID | NOT NULL | None |
| song_id | UUID | NOT NULL | None |
| played_at | TIMESTAMPTZ | NOT NULL | now() |
| session_id | UUID | NULL | None |

`session_id` nullable pada level tabel untuk mempertahankan kompatibilitas record historis.

Trusted recording function wajib menolak session ID NULL untuk setiap record baru.

### 3.2 Existing Constraints

Constraint berikut tetap dipertahankan:

- Primary key pada `id`.
- Foreign key `user_id` ke `public.users(id)`.
- Foreign key `song_id` ke `public.songs(id)`.
- Existing deletion policies.
- Database-generated `id`.
- Database-generated `played_at`.

Tidak ada perubahan terhadap foreign key atau deletion policy yang telah disetujui.

## 4. Session Uniqueness Design

### 4.1 Unique Index

Rancangan menggunakan partial unique index:

`CREATE UNIQUE INDEX ... ON public.play_history (session_id) WHERE session_id IS NOT NULL;`

Nama index final ditetapkan dalam migration implementation.

Tujuan:

- Menjamin satu session ID hanya digunakan satu record.
- Mempertahankan kemungkinan banyak record historis dengan session ID NULL.
- Tidak membatasi user untuk memutar lagu yang sama dalam session baru.

### 4.2 Uniqueness Scope

Keunikan bersifat global, bukan per user.

Contoh:

| Session ID | User | Song | Result |
|---|---|---|---|
| S1 | U1 | A | New record |
| S1 | U1 | A | Idempotent |
| S1 | U2 | A | Conflict |
| S1 | U1 | B | Conflict |
| S2 | U1 | A | New record |


## 5. Database Roles

Rancangan menggunakan pemisahan tiga jenis role.

### 5.1 Ktor Login Role

Role khusus untuk koneksi PostgreSQL dari Ktor.

Persyaratan:

- Memiliki LOGIN.
- Bukan superuser.
- Tidak memiliki BYPASSRLS.
- Tidak memiliki hak INSERT, UPDATE, atau DELETE langsung pada `public.play_history`.
- Tidak memiliki hak SELECT langsung pada tabel apabila tidak diperlukan oleh kontrak integrasi.
- Hanya memiliki EXECUTE pada trusted recording function yang ditentukan.
- Tidak diberikan akses yang tidak diperlukan terhadap schema atau tabel lain.
- Tidak boleh menjadi pemilik trusted function.

Nama role final harus ditetapkan setelah pemeriksaan existing roles dan konfigurasi database.

### 5.2 Function Owner Role

Role khusus pemilik trusted recording function.

Persyaratan:

- NOLOGIN.
- Bukan superuser.
- Tidak memiliki BYPASSRLS.
- Bukan pemilik tabel `public.play_history`.
- Memiliki USAGE pada schema yang diperlukan.
- Memiliki INSERT dan SELECT minimum pada `public.play_history`.
- Tidak memiliki UPDATE atau DELETE pada `public.play_history`.
- Tidak memiliki privilege yang tidak diperlukan terhadap tabel lain.

Function owner menjalankan operasi database melalui trusted function dengan SECURITY DEFINER.

Hak INSERT dan SELECT tetap harus tunduk pada RLS. Role ini tidak boleh melewati RLS menggunakan privilege administratif.

### 5.3 Existing Supabase Roles

Role `anon` dan `authenticated` tidak boleh memperoleh hak direct INSERT terhadap Play History.

Hak SELECT tetap mengikuti kebijakan RLS yang telah disetujui.

Tidak boleh ada privilege lama yang tanpa sengaja mempertahankan direct INSERT untuk role tersebut.

## 6. Trusted Recording Function Design

### 6.1 Function Responsibility

Fungsi database bertanggung jawab untuk:

1. Memvalidasi parameter.
2. Menolak session ID NULL.
3. Mencoba membuat record baru.
4. Menangani duplicate session ID.
5. Mengembalikan record existing jika identitas dan song cocok.
6. Menghasilkan conflict jika session digunakan oleh identitas atau song berbeda.
7. Mempertahankan database-generated `id` dan `played_at`.

### 6.2 Proposed Function Interface

Rancangan interface:

`private.record_play_history(p_user_id UUID, p_song_id UUID, p_session_id UUID)`

Schema `private` merupakan usulan untuk menempatkan fungsi di luar schema API yang digunakan client.

Nama schema dan function wajib diperiksa terhadap konfigurasi Supabase project sebelum implementasi.

### 6.3 Security Configuration

Fungsi direncanakan menggunakan SECURITY DEFINER dengan ketentuan:

- Owner adalah dedicated NOLOGIN role.
- `search_path` ditetapkan secara eksplisit dan aman.
- Referensi tabel menggunakan schema-qualified names.
- EXECUTE privilege untuk PUBLIC dicabut.
- EXECUTE diberikan hanya kepada Ktor login role.
- Function owner tidak boleh mempunyai BYPASSRLS.
- Function owner tidak boleh menjadi pemilik tabel.
- Perilaku RLS diuji menggunakan function owner yang sebenarnya.

SECURITY DEFINER tidak dianggap aman hanya karena owner function bukan superuser.

### 6.4 Input Validation

| Input | Validation |
|---|---|
| p_user_id | Must not be NULL |
| p_song_id | Must not be NULL |
| p_session_id | Must not be NULL |

Keberadaan user dan song tetap dilindungi oleh foreign key yang sudah ada.

### 6.5 RLS Policy for Function Owner

Function owner memerlukan policy khusus agar fungsi dapat menjalankan INSERT dan SELECT yang dibutuhkan.

Rancangan policy:

- INSERT policy hanya berlaku untuk dedicated function owner.
- SELECT policy hanya berlaku untuk dedicated function owner.
- Policy INSERT wajib memvalidasi `user_id`, `song_id`, dan `session_id` non-NULL.
- Policy SELECT memungkinkan function owner membaca record yang diperlukan untuk memeriksa idempotency.
- Policy tidak boleh memberikan akses lintas fungsi atau privilege administratif yang tidak diperlukan.

Karena function owner merupakan trusted database role, validasi identitas pengguna tetap dilakukan oleh Ktor sebelum fungsi dipanggil.

Policy final harus diverifikasi terhadap PostgreSQL RLS semantics, termasuk perilaku `SECURITY DEFINER`.

## 7. Idempotency and Concurrency Design

### 7.1 Expected Behavior

Fungsi menggunakan unique index sebagai perlindungan utama terhadap duplikasi session.

Rancangan operasi:

1. Validasi semua parameter.
2. Coba INSERT menggunakan session ID.
3. Gunakan conflict target yang sesuai dengan partial unique index.
4. Jika INSERT berhasil, kembalikan record baru.
5. Jika konflik terjadi, baca record yang sudah menggunakan session tersebut.
6. Bandingkan `user_id` dan `song_id`.
7. Jika keduanya cocok, kembalikan record existing.
8. Jika salah satu berbeda, kembalikan conflict.

### 7.2 Partial Unique Index Conflict Target

Karena uniqueness menggunakan partial unique index:

`CREATE UNIQUE INDEX ... ON public.play_history (session_id) WHERE session_id IS NOT NULL;`

Implementasi `INSERT ... ON CONFLICT` harus menggunakan conflict target yang dapat mengidentifikasi index tersebut.

Rancangan conflict target:

`ON CONFLICT (session_id) WHERE session_id IS NOT NULL DO NOTHING`

Engineer harus memverifikasi bahwa conflict target sesuai dengan definisi index yang benar-benar dibuat.

### 7.3 Existing Record Lookup

Setelah INSERT tidak menghasilkan record baru karena session sudah ada, fungsi harus membaca record existing berdasarkan `session_id`.

Pembacaan ulang dilakukan dalam transaksi yang benar-benar dapat melihat record yang menyebabkan konflik.

Jika row belum dapat dibaca karena kondisi concurrency atau visibility transaksi, implementasi harus menangani kondisi tersebut secara eksplisit, bukan menganggapnya sebagai keberhasilan.

### 7.4 Concurrent Request

Implementasi harus memperhatikan request dengan session ID sama yang masuk bersamaan.

Unique index menjadi mekanisme database untuk mencegah dua record dengan session ID yang sama.

Pengujian wajib membuktikan:

- Request identik tidak menghasilkan duplicate.
- Request dengan user berbeda menghasilkan conflict.
- Request dengan song berbeda menghasilkan conflict.
- Hasil tetap konsisten pada isolation level transaksi yang digunakan.

### 7.5 Error Handling

Kondisi conflict tidak boleh ditangani sebagai keberhasilan pencatatan baru.

Ktor harus dapat membedakan:

- Record baru berhasil dibuat.
- Record sebelumnya dikembalikan karena idempotency.
- Session conflict.
- Authentication failure.
- Database failure.

Format response API ditetapkan pada task integrasi Ktor.

## 8. RLS and Privilege Matrix

### 8.1 Privilege Matrix

| Role | SELECT | INSERT | UPDATE | DELETE | Function EXECUTE |
|---|---|---|---|---|---|
| anon | Denied | Denied | Denied | Denied | Denied |
| authenticated | Own records only | Denied | Denied | Denied | Denied |
| Ktor login role | No direct access required | Denied | Denied | Denied | Allowed |
| Function owner | Restricted by dedicated RLS policy | Restricted by dedicated RLS policy | Denied | Denied | Owner |
| Migration administrator | According to migration authority | Administrative | Administrative | Administrative | Administrative |

### 8.2 Function Owner Table Privileges

Function owner hanya membutuhkan:

- USAGE pada schema terkait.
- INSERT pada kolom yang diperlukan untuk pencatatan.
- SELECT pada kolom yang diperlukan untuk pemeriksaan idempotency.

Function owner tidak membutuhkan:

- UPDATE.
- DELETE.
- TRUNCATE.
- REFERENCES.
- TRIGGER.
- Ownership terhadap tabel.

### 8.3 RLS Requirements

RLS harus membatasi operasi function owner melalui policy khusus.

Pengujian wajib membuktikan:

1. Function owner bukan table owner.
2. Function owner tidak mempunyai BYPASSRLS.
3. INSERT hanya dapat dilakukan melalui jalur fungsi yang ditentukan.
4. SELECT hanya digunakan untuk kebutuhan idempotency.
5. Role `authenticated` tidak dapat direct INSERT.
6. Role `anon` tidak dapat direct INSERT.
7. Ktor login role tidak dapat melakukan direct DML.
8. PUBLIC tidak dapat EXECUTE trusted function.

### 8.4 Security Verification

Privilege harus diperiksa melalui katalog PostgreSQL dan diuji menggunakan role aktual.

Pemeriksaan tidak boleh hanya mengandalkan definisi GRANT dalam migration.

Hasil pengujian harus menunjukkan privilege efektif setelah seluruh migration diterapkan.

## 9. Migration Sequence

Migration baru direncanakan menjalankan perubahan dalam urutan berikut:

1. Memeriksa kondisi existing schema dan role.
2. Menambahkan kolom `session_id` dengan tipe UUID dan nullable.
3. Membuat partial unique index untuk session ID non-NULL.
4. Membuat atau menyiapkan dedicated database roles.
5. Menetapkan privilege minimum function owner.
6. Mencabut direct INSERT privilege yang tidak lagi diperbolehkan.
7. Menghapus atau mengganti INSERT policy lama yang sudah tidak sesuai.
8. Membuat trusted recording function.
9. Menetapkan function owner.
10. Mengatur SECURITY DEFINER dan safe search_path.
11. Mengatur EXECUTE privileges.
12. Memverifikasi privilege dan RLS behavior.

Migration harus mempertahankan record historis dan tidak boleh melakukan penghapusan data.

Urutan final harus diverifikasi terhadap migration yang benar-benar ada dan status penerapannya.

## 10. Testing Matrix

### 10.1 Schema Tests

- `session_id` tersedia dan bertipe UUID.
- Record lama dapat tetap memiliki NULL.
- Unique index menolak duplicate non-NULL session ID.
- Existing foreign keys tetap tersedia.
- Default `id` tetap berfungsi.
- Default `played_at` tetap berfungsi.

### 10.2 Function Tests

- NULL user ditolak.
- NULL song ditolak.
- NULL session ditolak.
- Session baru menghasilkan record.
- Session sama dengan user dan song sama menghasilkan record existing.
- Session sama dengan user berbeda menghasilkan conflict.
- Session sama dengan song berbeda menghasilkan conflict.

### 10.3 Privilege Tests

- `anon` tidak dapat direct INSERT.
- `authenticated` tidak dapat direct INSERT.
- Ktor login role tidak dapat direct INSERT.
- Ktor login role tidak dapat direct UPDATE.
- Ktor login role tidak dapat direct DELETE.
- Ktor login role dapat EXECUTE trusted function.
- PUBLIC tidak dapat EXECUTE trusted function.
- Function owner tidak dapat login.
- Function owner tidak mempunyai BYPASSRLS.

### 10.4 Concurrency Tests

- Dua request session sama tidak menghasilkan dua record.
- Request identik menghasilkan hasil idempotent.
- Request dengan user berbeda menghasilkan conflict.
- Request dengan song berbeda menghasilkan conflict.

### 10.5 Regression Tests

- Read access user sendiri tetap berjalan.
- Read access user lain tetap ditolak.
- Record historis tidak hilang.
- Existing foreign key behavior tidak berubah.
- Existing deletion policies tidak berubah.

## 11. Implementation Preconditions

Sebelum migration dibuat, Engineer harus memeriksa:

1. Seluruh migration yang sudah ada.
2. Status migration pada target database.
3. Konfigurasi schema Supabase.
4. Existing role names dan privilege.
5. Existing RLS policies.
6. Existing grants.
7. Existing indexes.
8. PostgreSQL version compatibility.

Jangan mengasumsikan migration lokal sudah diterapkan pada Supabase Cloud.

Jangan mengubah migration lama yang mungkin sudah diterapkan.

## 12. Security Risks

Risiko yang wajib diuji:

- Function owner dapat melewati RLS secara tidak disengaja.
- Function menggunakan search_path yang tidak aman.
- Ktor login role memiliki privilege berlebihan.
- Direct INSERT privilege masih tersedia melalui grant lama.
- PUBLIC masih memiliki EXECUTE privilege.
- Concurrent requests menghasilkan hasil tidak konsisten.
- Migration merusak kompatibilitas record historis.

## 13. Acceptance Criteria

R2 dapat dinyatakan siap menjadi pedoman implementasi apabila:

1. Struktur tabel target telah didefinisikan.
2. Nullable compatibility untuk data historis telah ditentukan.
3. Global session uniqueness telah ditentukan.
4. Database role separation telah didefinisikan.
5. Trusted function interface telah ditentukan.
6. Idempotency behavior telah ditentukan.
7. Concurrency behavior telah ditentukan.
8. RLS dan privilege matrix telah didefinisikan.
9. Migration sequence telah ditentukan.
10. Testing matrix telah ditentukan.
11. Seluruh keputusan kompatibel dengan T-15D-R1.
12. Tidak ada perubahan di luar scope T-15D.

## 14. Restrictions

Dokumen ini tidak memberikan izin untuk:

- Menjalankan migration.
- Mengubah Supabase Cloud.
- Menjalankan SQL pada database remote.
- Melakukan deployment.
- Mengubah SRS v0.1.
- Mengimplementasikan T-15G atau MusicBrainz.
- Melakukan commit atau push tanpa review dan persetujuan pemilik proyek.

## 15. Decision Boundary

T-15D-R2 merupakan rancangan implementasi database berdasarkan baseline T-15D-R1.

Status dokumen ini tetap DRAFT sampai memperoleh persetujuan pemilik proyek.

Implementasi hanya boleh dimulai setelah desain disetujui dan task implementasi diberikan secara eksplisit.

---

**End of Document**