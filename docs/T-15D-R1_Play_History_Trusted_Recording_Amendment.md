
# T-15D-R1 — Play History Trusted Recording Amendment

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-15D — Play History Trusted Recording  
**Document Type:** Technical Design Amendment  
**Version:** 1.0  
**Status:** FINAL REVIEW CANDIDATE — PENDING OWNER APPROVAL

---

## 1. Purpose

Dokumen ini menetapkan rancangan teknis untuk mekanisme pencatatan Play History melalui jalur backend tepercaya (*trusted recording path*).

Tujuan utama perubahan ini adalah memastikan bahwa pencatatan Play History tidak dapat dilakukan secara langsung oleh Android client dengan menentukan identitas pengguna atau memanipulasi data pencatatan.

Pencatatan dilakukan melalui alur:

1. Android Playback Service menjalankan aturan pencatatan playback berdasarkan D-13.
2. Android mengirim permintaan pencatatan kepada Ktor Backend.
3. Ktor memverifikasi Supabase JWT.
4. Ktor memperoleh identitas pengguna dari klaim `sub` pada JWT yang telah diverifikasi.
5. Ktor meneruskan permintaan pencatatan ke PostgreSQL menggunakan database login role khusus.
6. PostgreSQL menjalankan fungsi pencatatan tepercaya.
7. PostgreSQL menghasilkan data Play History dengan `id` dan `played_at` yang dikelola database.

Dokumen ini merupakan amendment desain teknis T-15D dan tidak mengubah SRS v0.1.

## 2. Scope

### 2.1 Included

Rancangan ini mencakup:

- Trusted recording architecture.
- Android-to-Ktor request flow.
- Supabase JWT verification.
- User identity derivation.
- Database role separation.
- Trusted PostgreSQL function.
- `session_id` uniqueness and idempotency.
- Protection against direct client insertion.
- Database-level security requirements.
- Testing requirements and acceptance criteria.

### 2.2 Excluded

Hal-hal berikut tidak termasuk dalam amendment ini:

- MusicBrainz integration (T-15G).
- Perubahan fitur katalog musik.
- Perubahan UI di luar kebutuhan integrasi pencatatan Play History.
- Perubahan SRS v0.1.
- Deployment ke Supabase Cloud.
- Eksekusi migration pada database remote.
- Perubahan fitur autentikasi di luar kebutuhan verifikasi JWT.
- Perubahan kebijakan penghapusan data Play History.
- Refactor besar pada arsitektur aplikasi.

## 3. Existing Baseline

Rancangan ini mempertahankan keputusan database yang telah disetujui sebelumnya.

### 3.1 Existing Play History Structure

Tabel `public.play_history` memiliki struktur dasar:

| Column | Description |
|---|---|
| `id` | UUID primary key, dibuat oleh database |
| `user_id` | Identitas pengguna |
| `song_id` | Identitas lagu |
| `played_at` | Waktu pencatatan, dibuat oleh database |

Amendment ini menambahkan `session_id` sebagai identitas unik sesi playback.

### 3.2 Existing Relationship

Relasi tetap dipertahankan:

- `user_id` mengacu pada `public.users(id)`.
- `song_id` mengacu pada `public.songs(id)`.
- Penghapusan user mengikuti kebijakan foreign key yang telah disetujui.
- Penghapusan song tetap mengikuti kebijakan `ON DELETE RESTRICT`.

Tidak ada perubahan terhadap foreign key yang sudah disetujui.

### 3.3 Existing Access Policy

Pengguna hanya dapat membaca Play History miliknya sendiri.

Pengguna tidak diperbolehkan melakukan perubahan langsung terhadap Play History melalui aplikasi.

Pencatatan baru dilakukan melalui trusted recording path yang dijelaskan dalam dokumen ini.

## 4. Playback Recording Boundary

### 4.1 D-13 Responsibility

Aturan penentuan apakah playback layak dicatat tetap menjadi tanggung jawab Android Playback Service.

Ktor Backend tidak bertugas membuktikan apakah audio benar-benar telah didengar oleh pengguna.

### 4.2 Playback Threshold

Aturan D-13 yang telah disetujui tetap berlaku:

\[
T = \min(30.000\text{ ms}, 50\% \times \text{song duration})
\]

Ketentuan:

- Playback harus memenuhi threshold.
- Waktu pause tidak dihitung.
- Waktu buffering tidak dihitung.
- Seeking melewati threshold tidak otomatis dianggap memenuhi threshold.
- Maksimal satu pencatatan untuk satu playback session.
- Replay yang dimulai sebagai session baru dapat menghasilkan record baru.

### 4.3 Backend Responsibility

Ktor bertanggung jawab untuk:

- Memverifikasi autentikasi request.
- Memperoleh identitas pengguna yang tepercaya.
- Memvalidasi parameter request.
- Meneruskan permintaan pencatatan ke database.
- Menangani hasil pencatatan dan konflik session.

Ktor tidak menggantikan logika threshold playback Android.

## 5. Trusted Recording Architecture

### 5.1 Architecture Flow

Alur pencatatan:

```text
Android Application
        |
        | Playback reaches D-13 threshold
        |
        v
Android Playback Service
        |
        | POST recording request
        | Authorization: Bearer JWT
        | song_id
        | session_id
        v
Ktor Backend
        |
        | Verify Supabase JWT
        | Derive user_id from verified JWT sub
        |
        v
PostgreSQL Trusted Recording Function
        |
        | Validate session_id
        | Enforce idempotency
        | Insert Play History
        |
        v
public.play_history
```

### 5.2 Trust Boundary

Android client merupakan pihak yang tidak dipercaya untuk menentukan `user_id`.

Ktor Backend menjadi trusted application layer setelah berhasil memverifikasi JWT.

PostgreSQL menjadi lapisan terakhir untuk menjaga integritas data dan konsistensi pencatatan.

## 6. JWT Verification

### 6.1 Verification Requirements

Setiap request pencatatan harus memiliki Supabase access token yang valid.

Ktor harus melakukan verifikasi terhadap:

- JWT signature.
- Expected issuer.
- Expected audience sesuai konfigurasi Supabase.
- Expiration time.
- Subject (`sub`).

Metode verifikasi harus mengikuti konfigurasi autentikasi Supabase yang benar-benar digunakan oleh project.

Jangan mengasumsikan satu metode verifikasi tertentu sebelum konfigurasi project diperiksa.

### 6.2 User Identity Derivation

`user_id` harus diperoleh dari klaim `sub` pada JWT yang telah berhasil diverifikasi.

Ktor tidak boleh mempercayai `user_id` yang dikirim oleh Android client.

Apabila request berisi `user_id` tambahan dari client, nilai tersebut tidak boleh menjadi sumber identitas untuk pencatatan.

### 6.3 Invalid Authentication

Request harus ditolak apabila:

- Authorization header tidak tersedia.
- JWT tidak valid.
- JWT telah kedaluwarsa.
- Signature tidak valid.
- Issuer tidak sesuai.
- Audience tidak sesuai.
- Subject tidak tersedia atau tidak valid.

Request yang tidak terautentikasi tidak boleh menghasilkan record Play History.

## 7. Session Identity and Idempotency

### 7.1 Session ID

Setiap playback session harus mempunyai `session_id` berupa UUID.

Ketentuan:

- `session_id` wajib tersedia untuk seluruh record Play History baru.
- Record historis yang sudah ada boleh mempertahankan nilai `NULL`.
- `session_id` harus unik secara global.
- Keunikan tidak dibatasi berdasarkan `user_id`.

### 7.2 Idempotency Rules

Perilaku pencatatan ditentukan sebagai berikut:

| Condition | Expected Result |
|---|---|
| Same session, same user, same song | Return existing record; no duplicate |
| Same session, different user | Reject conflict |
| Same session, different song | Reject conflict |
| New session, same user, same song | Create a new record |
| Missing session ID | Reject request |

### 7.3 Global Uniqueness

Database harus memastikan satu `session_id` hanya dapat digunakan oleh satu record Play History.

Untuk kompatibilitas dengan data historis, record dengan `session_id IS NULL` tetap diperbolehkan.

Implementasi dapat menggunakan unique constraint atau unique index yang sesuai, dengan tetap memperhatikan kompatibilitas data lama.

### 7.4 Concurrent Requests

Dua request yang menggunakan `session_id` sama tidak boleh menghasilkan dua record.

Database harus menangani kemungkinan request bersamaan melalui mekanisme uniqueness dan transaksi yang aman.

Hasil akhir harus mengikuti aturan idempotency pada bagian 7.2.

## 8. Database Role Separation

### 8.1 Ktor Database Login Role

Ktor menggunakan dedicated PostgreSQL login role.

Role ini:

- Tidak boleh mempunyai hak INSERT langsung ke `public.play_history`.
- Tidak boleh mempunyai hak UPDATE langsung ke `public.play_history`.
- Tidak boleh mempunyai hak DELETE langsung ke `public.play_history`.
- Hanya memperoleh hak EXECUTE terhadap trusted recording function yang telah ditentukan.
- Tidak boleh menggunakan superuser privilege.
- Tidak boleh menggunakan `BYPASSRLS`.

### 8.2 Trusted Function Owner

Trusted recording function harus dimiliki dedicated `NOLOGIN` role.

Role ini:

- Tidak boleh digunakan untuk login langsung.
- Tidak boleh menjadi superuser.
- Tidak boleh memiliki `BYPASSRLS`.
- Tidak boleh menjadi pemilik tabel `public.play_history`.
- Hanya memperoleh privilege database yang diperlukan oleh fungsi.

### 8.3 Function Execution

Fungsi pencatatan dapat menggunakan `SECURITY DEFINER` apabila hasil pengujian keamanan membuktikan konfigurasi tersebut aman.

Ketentuan minimum:

- Function owner adalah dedicated `NOLOGIN` role.
- `search_path` harus ditetapkan secara eksplisit dan aman.
- Objek database harus direferensikan secara eksplisit jika diperlukan.
- Hak EXECUTE tidak boleh diberikan kepada `PUBLIC`.
- Hak EXECUTE hanya diberikan kepada Ktor database login role yang ditentukan.
- Role `anon` dan `authenticated` tidak boleh memiliki akses langsung ke fungsi tersebut kecuali terdapat keputusan terpisah yang menyetujuinya.

`SECURITY DEFINER` tidak otomatis dianggap aman. Efeknya terhadap RLS wajib diuji secara eksplisit.

## 9. Trusted Recording Function Requirements

Fungsi database harus memenuhi ketentuan berikut:

1. Menerima identitas pengguna yang diperoleh Ktor dari JWT terverifikasi.
2. Menerima `song_id`.
3. Menerima `session_id`.
4. Menolak nilai `session_id` NULL.
5. Memastikan `session_id` belum digunakan oleh kombinasi identitas lain.
6. Menghasilkan satu record baru apabila session belum pernah dicatat.
7. Mengembalikan record yang sudah ada apabila session, user, dan song sama.
8. Menghasilkan konflik apabila session digunakan oleh user atau song yang berbeda.
9. Menggunakan nilai default database untuk `id`.
10. Menggunakan nilai default database untuk `played_at`.
11. Tidak menyediakan mekanisme UPDATE atau DELETE Play History.
12. Tidak mengizinkan pencatatan duplikat akibat concurrent request.

Fungsi tidak boleh mempercayai identitas pengguna yang berasal langsung dari Android client.

## 10. RLS and Privilege Requirements

### 10.1 Direct Client Access

Direct INSERT ke `public.play_history` oleh role `authenticated` harus ditolak.

Direct INSERT oleh role `anon` juga harus ditolak.

Aplikasi tidak boleh memiliki jalur pencatatan alternatif yang melewati trusted recording function.

### 10.2 Read Access

Aturan pembacaan tetap mempertahankan prinsip:

- Pengguna hanya dapat membaca Play History miliknya sendiri.
- Pengguna tidak dapat membaca Play History pengguna lain.
- Admin tidak otomatis memperoleh akses membaca Play History seluruh pengguna hanya karena mempunyai hak administrasi katalog.

### 10.3 Function Owner RLS Behavior

RLS harus diuji menggunakan role pemilik fungsi yang sebenarnya.

Pengujian wajib membuktikan:

- Function owner bukan table owner.
- Function owner tidak mempunyai `BYPASSRLS`.
- Kebijakan RLS yang diperlukan berlaku terhadap function owner.
- Fungsi tidak dapat digunakan untuk melewati batas keamanan yang telah disetujui.

## 11. Migration Strategy

Implementasi database harus menggunakan migration baru.

Migration lama yang telah menjadi baseline tidak boleh diedit untuk mengubah histori implementasi.

Perubahan migration yang diperlukan harus mencakup:

- Penambahan kolom `session_id`.
- Penerapan uniqueness terhadap nilai `session_id` non-NULL.
- Pencabutan direct INSERT privilege yang sebelumnya diberikan kepada `authenticated`.
- Penghapusan atau penyesuaian policy INSERT lama.
- Pembuatan dedicated database roles sesuai privilege yang diperlukan.
- Pembuatan trusted recording function.
- Pemberian EXECUTE privilege secara terbatas.
- Pengujian kompatibilitas data historis.

Migration harus aman terhadap data Play History yang telah ada.

Tidak boleh menghapus atau mengubah record historis sebagai bagian dari amendment ini.

## 12. Testing Requirements

### 12.1 Authentication Tests

| Test | Expected Result |
|---|---|
| Missing JWT | Rejected |
| Invalid JWT | Rejected |
| Expired JWT | Rejected |
| Invalid signature | Rejected |
| Valid JWT | Accepted for further validation |
| Missing subject | Rejected |

### 12.2 Session Tests

| Test | Expected Result |
|---|---|
| New session ID | One record created |
| Same session, same user, same song | Existing record returned |
| Same session, different user | Conflict |
| Same session, different song | Conflict |
| NULL session ID | Rejected |
| New session for same song | New record created |

### 12.3 Database Privilege Tests

| Test | Expected Result |
|---|---|
| `authenticated` direct INSERT | Denied |
| `anon` direct INSERT | Denied |
| Ktor role direct INSERT | Denied |
| Ktor role direct UPDATE | Denied |
| Ktor role direct DELETE | Denied |
| Ktor role EXECUTE trusted function | Allowed |
| `PUBLIC` EXECUTE trusted function | Denied |
| Function owner login | Not possible |
| Function owner `BYPASSRLS` | Not allowed |

### 12.4 Concurrency Tests

Pengujian harus mengirim request bersamaan dengan `session_id` yang sama.

Hasil yang diharapkan:

- Tidak ada duplicate record.
- Tidak ada dua record dengan session ID yang sama.
- Request dengan identitas dan song yang sama menghasilkan hasil idempotent.
- Request dengan identitas atau song berbeda menghasilkan conflict.

### 12.5 Historical Data Tests

Pengujian harus memastikan:

- Record lama tetap tersedia.
- Record lama boleh mempunyai `session_id` NULL.
- Penambahan unique index tidak merusak record lama.
- Record baru melalui fungsi selalu mempunyai `session_id` non-NULL.

## 13. Acceptance Criteria

T-15D implementation dapat dinyatakan memenuhi amendment ini apabila:

1. Android menggunakan trusted recording endpoint.
2. Ktor memverifikasi Supabase JWT sebelum memproses pencatatan.
3. `user_id` berasal dari verified JWT subject.
4. Client tidak dapat menentukan identitas pengguna untuk pencatatan.
5. Ktor tidak mempunyai direct INSERT privilege pada tabel Play History.
6. Trusted function menggunakan dedicated `NOLOGIN` owner.
7. Function owner tidak mempunyai superuser atau `BYPASSRLS`.
8. Function menggunakan konfigurasi `search_path` yang aman.
9. `session_id` unik secara global untuk nilai non-NULL.
10. Idempotency berjalan sesuai aturan pada bagian 7.2.
11. Concurrent requests tidak menghasilkan duplicate record.
12. Direct INSERT dari `anon` dan `authenticated` ditolak.
13. Pengguna hanya dapat membaca Play History miliknya sendiri.
14. Record historis tetap kompatibel.
15. Seluruh pengujian keamanan dan fungsional yang relevan berhasil.
16. Tidak ada perubahan di luar scope T-15D.

## 14. Implementation Restrictions

Persetujuan dokumen ini tidak otomatis memberikan izin untuk:

- Menjalankan migration pada Supabase Cloud.
- Mengubah konfigurasi Supabase Cloud.
- Melakukan deployment.
- Menjalankan SQL pada database remote.
- Mengubah SRS v0.1.
- Mengimplementasikan T-15G atau MusicBrainz.
- Melakukan commit atau push tanpa review dan persetujuan pemilik proyek.

Implementasi hanya dapat dimulai setelah desain dan task implementasi memperoleh persetujuan yang diperlukan.

## 15. Risks and Security Considerations

Risiko utama yang harus diperhatikan:

1. JWT verification yang tidak lengkap dapat menyebabkan pencatatan menggunakan identitas yang salah.
2. Direct INSERT privilege dapat memungkinkan client melewati trusted recording path.
3. Function owner dengan privilege berlebihan dapat melewati batas keamanan RLS.
4. `SECURITY DEFINER` dengan `search_path` yang tidak aman dapat membuka risiko pemanggilan objek yang tidak diharapkan.
5. Unique session enforcement yang tidak benar dapat menghasilkan duplicate record.
6. Race condition dapat menghasilkan perilaku idempotency yang tidak konsisten.
7. Perubahan migration yang tidak kompatibel dapat merusak akses terhadap data historis.

Seluruh risiko tersebut harus diuji sebelum implementasi dinyatakan selesai.

## 16. Final Decision Boundary

Dokumen ini menetapkan rancangan teknis untuk T-15D — Play History Trusted Recording.

Dokumen ini tidak mengubah requirement fungsional yang telah disetujui dan tidak mengubah SRS v0.1.

Status persetujuan final dokumen dan otorisasi implementasi tetap berada pada pemilik proyek.

---

**End of Document**
