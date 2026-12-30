# T-12F — Supabase Auth and Profile Provisioning Trigger

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** Auth/profile provisioning design specification only  
**Governing baseline:** SRS Melody v0.1 (locked), T-11B, T-11E D-10/D-16/D-17, D-18, and approved backend design decisions

## 1. Tujuan

Menetapkan spesifikasi alur signup Supabase Auth dan provisioning satu profil pada `public.users` setelah akun Auth dibuat. Spesifikasi memastikan identitas Auth dan profil konsisten, role publik tidak dapat dinaikkan, serta `display_name` memenuhi aturan D-16.

Dokumen ini menjadi dasar task implementasi terpisah. Dokumen tidak membuat atau menjalankan SQL, trigger, function, migration, maupun perubahan konfigurasi Supabase.

## 2. Baseline dan Batas Scope

1. SRS Melody v0.1 tetap terkunci.
2. T-11B tetap menjadi baseline desain Auth dan tabel users.
3. `users.id` harus identik dengan `auth.users.id`; tidak membuat UUID independen untuk profil.
4. Profil dibuat oleh database trigger tepercaya setelah insert akun Auth.
5. Role awal selalu `user`; signup publik tidak boleh memilih atau mengirim role untuk menetapkan Admin.
6. `display_name` berasal dari signup metadata yang dikirim melalui form registrasi Android dan divalidasi di sisi database tepercaya.
7. Tidak menambah tabel atau kolom.
8. Tidak membahas implementasi UI signup Android secara rinci, SMTP, RLS keseluruhan, Storage, atau deployment.
9. Tidak ada otorisasi untuk implementasi sampai spesifikasi dan task implementasi disetujui Project Owner.

## 3. Referensi Keputusan

| Referensi | Ketentuan |
|---|---|
| T-11B §9 | Trigger database tepercaya memprovision profil setelah akun baru dibuat pada `auth.users` |
| T-11B §5 | Kolom users: id, display_name, avatar, role, created_at |
| T-11E D-10 | Email verification wajib; password reset dan email-change confirmation aktif; anonymous sign-in nonaktif; Custom SMTP |
| T-11E D-16 | display_name wajib, 3–50 karakter, trim, Unicode, huruf/angka/spasi/tanda baca umum; tidak ada email fallback atau placeholder |
| T-11E D-17 | Admin pertama ditetapkan manual oleh pemilik melalui mekanisme administratif Supabase |
| D-18 | Database-generated UUID untuk ID tabel; users.id merupakan pengecualian dan mengikuti Auth ID |

## 4. Komponen dan Tanggung Jawab

| Komponen | Tanggung jawab |
|---|---|
| Android signup form | Meminta display name dan kredensial; mengirim display name sebagai signup metadata |
| Supabase Auth | Membuat dan mengelola identitas akun serta Auth UUID |
| Database trigger | Menjalankan provisioning profil secara tepercaya setelah insert pada `auth.users` |
| Provisioning function | Memvalidasi metadata yang dibutuhkan dan membuat row `public.users` dengan ID Auth yang sama serta role awal user |
| `public.users` | Menyimpan profil aplikasi dan role; bukan sumber kredensial autentikasi |

Prinsip keamanan:
- Client tidak memiliki kewenangan untuk menentukan role Admin.
- Nilai metadata dari client dianggap input tidak tepercaya dan wajib divalidasi.
- Provisioning tidak menggunakan email sebagai display name fallback.
- Service Role Key tidak boleh ditanam di APK atau disimpan pada repository publik.

## 5. Signup-to-Profile Flow

1. Pengguna mengisi form registrasi Android, termasuk display name.
2. Android mengirim signup ke Supabase Auth dan menyertakan display name melalui signup metadata.
3. Supabase Auth membuat row akun pada `auth.users`.
4. Database trigger tepercaya berjalan setelah insert tersebut.
5. Trigger mengambil Auth UUID dan display name dari metadata signup.
6. Provisioning function memvalidasi display name berdasarkan D-16.
7. Jika valid, function membuat satu row `public.users` dengan:
   - `id` = Auth UUID;
   - `display_name` = nilai yang telah divalidasi;
   - `role` = `user`;
   - `avatar` = NULL pada provisioning awal kecuali ada keputusan lain yang disetujui;
   - `created_at` = waktu database sesuai default baseline.
8. Jika provisioning berhasil, proses signup dapat berlanjut sesuai konfigurasi verifikasi email Supabase Auth.
9. Aplikasi tidak boleh menganggap pengguna siap memakai fitur aplikasi sebelum kondisi autentikasi dan profil yang diwajibkan terpenuhi.

### 5.1 Kegagalan Provisioning

- Jika metadata display name tidak tersedia, kosong, atau tidak valid, provisioning harus gagal secara terkendali.
- Tidak boleh membuat profil dengan nama placeholder, email, atau string default yang tidak disetujui.
- Kegagalan provisioning harus menggagalkan transaksi pembuatan akun Auth yang memicunya, bukan meninggalkan akun tanpa profil yang dianggap valid.
- Error harus cukup informatif untuk diagnosis internal, tetapi tidak membocorkan detail database atau informasi sensitif kepada client.
- Perilaku pesan error yang ditampilkan kepada pengguna ditentukan pada task integrasi Android, bukan oleh dokumen ini.

**Catatan transaksi:** karena trigger berjalan dalam transaksi database yang sama dengan insert Auth, exception dari provisioning perlu membatalkan operasi insert pemicunya. Perilaku aktual wajib diverifikasi melalui integration test pada project development sebelum dinyatakan selesai.

## 6. Display Name Validation — D-16

| Aturan | Ketentuan |
|---|---|
| Wajib | Nilai harus tersedia |
| Panjang minimum | 3 karakter |
| Panjang maksimum | 50 karakter |
| Whitespace | Trim spasi awal dan akhir |
| Setelah trim | Tidak boleh kosong |
| Karakter | Mendukung Unicode; huruf, angka, spasi, dan tanda baca umum |
| Fallback | Tidak menggunakan email |
| Placeholder | Tidak membuat nilai otomatis |
| Schema | Tidak menambah kolom |

Hal yang belum boleh diasumsikan:
- Nama key metadata yang persis untuk display name.
- Daftar final tanda baca yang diperbolehkan.
- Apakah whitespace internal berulang dinormalisasi atau hanya dipertahankan setelah trim.
- Apakah panjang dihitung berdasarkan Unicode code point, grapheme cluster, atau aturan lain.

Butir tersebut harus diputuskan sebelum implementasi validasi final. Validasi Android saja tidak cukup; database tetap menjadi enforcement tepercaya.

## 7. Identity, Role, dan Profile Integrity

### 7.1 Identity

- `public.users.id` wajib sama persis dengan `auth.users.id`.
- Tidak ada pembuatan UUID kedua untuk row profil.
- Relasi Auth-to-profile satu-ke-satu.
- Profil tidak dibuat melalui insert publik dari Android.

### 7.2 Role

- Role saat signup selalu `user`.
- Metadata signup, request body, atau input Android tidak boleh menentukan role.
- Role `admin` hanya diberikan melalui prosedur administratif manual yang disetujui pada D-17.
- Trigger provisioning tidak boleh mempercayai claim atau metadata client untuk menetapkan Admin.
- Perubahan role harus melalui jalur tepercaya dan tidak menjadi bagian dari signup publik.

### 7.3 Profile Fields

| Kolom | Nilai provisioning awal |
|---|---|
| id | Auth UUID |
| display_name | Metadata signup yang lolos validasi |
| avatar | NULL |
| role | `user` |
| created_at | Default waktu database |

Tidak ada kolom tambahan, termasuk email, status verifikasi, atau metadata lain.

## 8. Security Design Requirements

1. Trigger harus berjalan melalui mekanisme database tepercaya, bukan hak akses yang diberikan kepada pengguna publik.
2. Implementasi function harus dievaluasi terhadap risiko privilege escalation dan akses tidak sengaja.
3. Jika function membutuhkan hak istimewa, desain implementasi harus membatasi privilege, menetapkan search path secara aman, dan membatasi siapa yang dapat menjalankan function secara langsung.
4. Tidak mengekspos fungsi provisioning sebagai endpoint publik yang dapat dipanggil bebas.
5. Tidak mempercayai metadata client untuk role atau atribut sensitif.
6. RLS pada `public.users` tetap mengikuti T-11B: pengguna hanya membaca profilnya sendiri; perubahan role tidak boleh dilakukan sendiri.
7. Hak akses trigger/function dan perilaku RLS harus diuji bersama agar provisioning tepercaya tidak gagal akibat policy yang salah konfigurasi.
8. Jangan menaruh secret/service role key pada aplikasi Android atau repository publik.

Detail teknis seperti owner function, SECURITY DEFINER atau SECURITY INVOKER, search_path final, privilege grant/revoke, dan mekanisme audit harus ditetapkan dalam desain implementasi sebelum SQL dibuat. Dokumen ini tidak memilih konfigurasi tersebut secara sepihak.

## 9. Failure Modes and Required Behavior

| Kondisi | Perilaku yang diwajibkan |
|---|---|
| Metadata display name tidak ada | Provisioning gagal; tidak membuat profil fallback |
| Display name hanya whitespace | Setelah trim kosong; provisioning gagal |
| Display name kurang dari 3 karakter | Provisioning gagal |
| Display name lebih dari 50 karakter | Provisioning gagal |
| Display name mengandung karakter di luar aturan final | Provisioning gagal |
| Auth UUID tidak tersedia | Provisioning gagal |
| Insert profil gagal | Insert Auth pemicu harus rollback |
| Client mengirim role=admin | Nilai diabaikan/ditolak; role provisioning tetap user |
| Client mencoba insert profil langsung | Ditolak oleh boundary akses/RLS |
| Profil sudah ada secara tidak terduga | Tidak boleh menimpa profil atau mengabaikan konflik secara diam-diam; perlu error dan investigasi |

## 10. Verification Plan for Future Implementation

Pengujian berikut wajib dilakukan pada task implementasi terpisah di project development:

1. Signup dengan display name valid menghasilkan tepat satu row profil.
2. UUID profil identik dengan UUID Auth.
3. Role profil selalu `user`, termasuk jika client menyertakan metadata role lain.
4. Avatar awal NULL dan timestamp menggunakan default database.
5. Signup tanpa display name tidak meninggalkan akun Auth tanpa profil.
6. Uji batas panjang: 2, 3, 50, dan 51 karakter.
7. Uji spasi awal/akhir, whitespace-only, Unicode, angka, huruf, dan tanda baca.
8. Uji metadata dengan tipe data yang tidak sesuai.
9. Uji kegagalan insert profil dan pastikan transaksi Auth pemicu rollback.
10. User biasa tidak dapat membuat profil untuk UUID pengguna lain.
11. User tidak dapat menaikkan role menjadi Admin.
12. Signup normal tetap mengikuti email verification wajib D-10.
13. Uji perilaku retry/duplikasi event tanpa menimpa profil yang telah ada.
14. Periksa log/error agar tidak membocorkan secret atau data sensitif.

Bukti penerimaan harus mencakup migration yang direview, test result, verifikasi row Auth dan profil, serta pemeriksaan hak akses. Keberhasilan satu signup manual saja tidak cukup.

## 11. Open Decisions Before Implementation

| ID | Hal yang perlu diputuskan | Status |
|---|---|---|
| F-01 | Nama key signup metadata untuk display_name | TBD |
| F-02 | Allowlist tanda baca dan definisi panjang Unicode | TBD |
| F-03 | Normalisasi whitespace internal | TBD |
| F-04 | Function privilege model, owner, dan search_path aman | TBD |
| F-05 | Detail privilege EXECUTE dan pembatasan pemanggilan langsung | TBD |
| F-06 | Error handling dan observability yang aman | TBD |
| F-07 | Perilaku retry/duplikasi provisioning | TBD |
| F-08 | Integrasi status email verification dengan kesiapan profil pada Android | TBD |

Penyelesaian TBD tidak boleh mengubah keputusan yang sudah disetujui tanpa persetujuan PM dan Project Owner.

## 12. Acceptance Criteria T-12F

- [ ] Flow signup sampai profile provisioning terdokumentasi.
- [ ] Trigger hanya membuat profil setelah insert Auth melalui jalur tepercaya.
- [ ] `users.id` sama dengan `auth.users.id`.
- [ ] Role awal selalu `user`; client tidak dapat menetapkan Admin.
- [ ] Display name divalidasi di sisi tepercaya sesuai D-16.
- [ ] Tidak ada fallback email, placeholder, atau kolom baru.
- [ ] Kegagalan provisioning tidak meninggalkan akun yang dianggap siap tanpa profil valid.
- [ ] Risiko privilege escalation dan akses function dibahas.
- [ ] Test plan mencakup keberhasilan, validasi batas, rollback, dan akses tidak sah.
- [ ] Semua TBD tercatat tanpa asumsi sepihak.
- [ ] Tidak ada SQL, migration, trigger, atau perubahan Supabase dibuat/dijalankan.

## 13. PM Disposition and Authorization Boundary

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026). Unresolved TBDs and implementation gates remain; acceptance does not authorize implementation.

T-12F adalah spesifikasi desain. Penerimaan dokumen tidak otomatis mengizinkan implementasi. Pembuatan migration/function/trigger, perubahan Auth atau RLS, pengujian yang mengubah data Supabase, deployment, dan integrasi Android memerlukan task implementasi serta persetujuan Project Owner tersendiri.

## 14. Riwayat Dokumen

| Versi | Keterangan |
|---|---|
| v0.1 | Draft awal spesifikasi Auth dan profile provisioning untuk review Project Owner |


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.
