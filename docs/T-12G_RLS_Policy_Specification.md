# T-12G — Row Level Security (RLS) Policy Specification

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** RLS policy design specification only; no policy SQL or deployment  
**Governing baseline:** SRS Melody v0.1 (locked), T-11B, T-11E, T-12D, T-12F, and approved backend decisions

## 1. Tujuan

Menjabarkan rancangan akses baris (Row Level Security/RLS) untuk sembilan tabel Melody. Spesifikasi ini menerjemahkan aturan autentikasi, ownership, akses katalog, dan role Admin menjadi matriks operasi SELECT, INSERT, UPDATE, dan DELETE.

Dokumen ini merupakan spesifikasi desain. Belum ada SQL policy, function helper, migration, perubahan privilege, atau konfigurasi Supabase yang dibuat/dijalankan.

## 2. Baseline dan Prinsip

1. SRS Melody v0.1 tetap terkunci.
2. T-11B adalah baseline desain RLS yang telah diterima.
3. Semua tabel yang diekspos melalui Supabase API harus dilindungi RLS sesuai keputusan desain.
4. Identitas pengguna berasal dari Supabase Auth melalui `auth.uid()`; ownership tidak boleh dipercaya dari klaim client yang dapat dimanipulasi.
5. Role Admin harus berasal dari sumber tepercaya, yaitu profil aplikasi yang diprovisioning dan dikelola melalui jalur administratif.
6. Katalog dapat dibaca semua pengguna terautentikasi; perubahan katalog hanya Admin.
7. Data personal hanya dapat diakses pemiliknya. Admin tidak otomatis memperoleh akses ke data personal pengguna.
8. RLS bukan pengganti constraint, foreign key, validasi input, atau privilege SQL.
9. Tidak menambah tabel, kolom, fitur, atau mengubah SRS.
10. Tidak ada otorisasi untuk implementasi sebelum task implementasi disetujui Project Owner.

## 3. Referensi Keputusan

| Referensi | Ketentuan |
|---|---|
| T-11B §10 | RLS matrix untuk sembilan tabel |
| T-11B keputusan PM | Katalog read untuk semua authenticated users; write Admin-only |
| T-11B keputusan PM | User hanya membaca profil miliknya sendiri |
| T-11B keputusan PM | Play History tidak dapat dihapus individual melalui aplikasi |
| T-11B §9 | Profile provisioning tepercaya; users.id = auth.users.id |
| T-11E D-17 | Admin pertama ditetapkan manual oleh Project Owner; signup publik role user |
| T-11E D-12 | Play History disimpan sampai akun dihapus |
| T-11E D-13 | Pencatatan Play History mengikuti threshold playback |
| T-12F | Auth/profile provisioning dan role awal user |
| D-22 | Git governance melalui branch/PR; bukan perubahan RLS |

## 4. Identitas dan Role Authorization

### 4.1 Identitas pengguna

- `auth.uid()` menjadi referensi identitas pengguna pada request terautentikasi.
- Untuk tabel `users`, baris profil pengguna harus memiliki `users.id = auth.uid()`.
- Untuk tabel personal, ownership diperiksa melalui foreign key pemilik yang berhubungan dengan `auth.uid()`.
- Request tanpa identitas Auth yang valid tidak memperoleh akses ke data yang mensyaratkan autentikasi.

### 4.2 Sumber role Admin

- Role aplikasi berada pada `public.users.role`.
- Role awal hasil signup selalu `user`.
- Role `admin` hanya ditetapkan melalui jalur administratif tepercaya sesuai D-17.
- Metadata signup atau nilai role yang dikirim client tidak boleh digunakan sebagai sumber otorisasi.
- Pemeriksaan Admin harus menggunakan sumber role yang tepercaya dan tidak boleh menciptakan recursive RLS evaluation pada tabel `users`.

**TBD implementasi:** mekanisme helper/claim tepercaya untuk memeriksa role Admin, hak EXECUTE, owner function, search_path, dan pencegahan recursion harus ditetapkan sebelum SQL policy dibuat. Jangan menggunakan user-editable metadata sebagai klaim Admin.

## 5. Policy Matrix

Matriks berikut merupakan perilaku yang diwajibkan, bukan policy aktif.

| Tabel | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| users | User hanya row miliknya | Hanya provisioning trigger tepercaya | Pemilik untuk field profil yang diizinkan; role tidak dapat diubah sendiri | Tidak melalui aplikasi |
| songs | Semua authenticated users | Admin | Admin | Admin, tunduk FK/restrict |
| artists | Semua authenticated users | Admin | Admin | Admin, tunduk FK/restrict |
| albums | Semua authenticated users | Admin | Admin | Admin, tunduk FK dan SET NULL album_id |
| genres | Semua authenticated users | Admin | Admin | Admin, tunduk SET NULL songs.genre_id |
| playlists | Pemilik playlist | Pemilik untuk dirinya sendiri | Pemilik; ownership tidak boleh dipindahkan | Pemilik |
| playlist_songs | Hanya jika playlist induk dimiliki user | Hanya pada playlist milik user | Hanya pemilik playlist induk | Hanya pemilik playlist induk |
| favorites | Pemilik favorite | User hanya untuk dirinya | Tidak diperlukan pada baseline | Pemilik favorite |
| play_history | Pemilik history | Hanya untuk dirinya melalui jalur pencatatan tepercaya | Tidak melalui aplikasi | Tidak melalui aplikasi |

## 6. Policy Requirements per Table

### 6.1 users

- SELECT: hanya row dengan `id = auth.uid()`.
- INSERT: tidak tersedia untuk client; profil dibuat oleh provisioning trigger tepercaya dari T-12F.
- UPDATE: hanya profil sendiri dan hanya field non-role yang diizinkan.
- DELETE: tidak tersedia melalui aplikasi; penghapusan akun Auth mengikuti cascade sesuai baseline.
- User tidak boleh membaca profil user lain, termasuk melalui akses Admin biasa.
- Role tidak boleh dinaikkan/diganti oleh pemilik profil.

**Catatan penting:** RLS mengatur baris, bukan pembatasan kolom. Pembatasan agar user hanya mengubah field profil non-role memerlukan kontrol tambahan seperti column-level privilege atau mekanisme update tepercaya. Detailnya wajib dirancang pada task implementasi; jangan menganggap policy UPDATE berbasis row saja sudah melindungi kolom role.

### 6.2 Catalog: songs, artists, albums, genres

- SELECT: seluruh pengguna yang telah terautentikasi.
- INSERT, UPDATE, DELETE: hanya Admin.
- Anonymous/unauthenticated request tidak memperoleh akses katalog melalui policy ini.
- Admin write tetap tunduk pada PK, UNIQUE, CHECK, FK, composite FK, dan deletion policy dari T-12E.
- Hak Admin katalog tidak memberikan akses ke playlist, favorites, atau play_history milik pengguna lain.

### 6.3 playlists

- SELECT: hanya pemilik, dengan kondisi `user_id = auth.uid()`.
- INSERT: client hanya boleh membuat playlist dengan `user_id = auth.uid()`.
- UPDATE: hanya pemilik. `user_id` tidak boleh dipindahkan ke pengguna lain.
- DELETE: hanya pemilik.
- Playlist boleh kosong dan nama playlist boleh sama sesuai baseline.

### 6.4 playlist_songs

- SELECT: hanya jika baris playlist induk dimiliki oleh `auth.uid()`.
- INSERT: hanya jika playlist induk dimiliki oleh `auth.uid()`; song harus merupakan row katalog yang valid.
- UPDATE: hanya jika playlist induk dimiliki oleh `auth.uid()`; perubahan tidak boleh memindahkan relasi ke playlist milik pengguna lain.
- DELETE: hanya jika playlist induk dimiliki oleh `auth.uid()`.
- Pemeriksaan ownership wajib dilakukan melalui relasi ke tabel `playlists`, bukan mempercayai `playlist_id` dari client.
- Constraint PK komposit dan position > 0 tetap berlaku.

### 6.5 favorites

- SELECT: hanya row dengan `user_id = auth.uid()`.
- INSERT: hanya untuk `user_id = auth.uid()`.
- UPDATE: tidak diperlukan pada baseline; relasi favorite dapat dihapus lalu dibuat kembali.
- DELETE: hanya pemilik row.
- PK komposit mencegah favorite duplikat untuk pasangan user/song.

### 6.6 play_history

- SELECT: hanya pemilik dengan `user_id = auth.uid()`.
- INSERT: hanya untuk pengguna yang terautentikasi dan hanya melalui alur pencatatan yang memenuhi D-13.
- UPDATE: tidak diizinkan melalui aplikasi.
- DELETE: tidak diizinkan melalui aplikasi, termasuk penghapusan satu record oleh pemilik.
- Retensi sampai akun dihapus; tidak ada auto-delete berdasarkan umur (D-12).
- Admin tidak otomatis memperoleh akses baca ke history pribadi.

**Catatan penting:** policy ownership INSERT saja tidak membuktikan bahwa threshold playback D-13 terpenuhi. Enforcement threshold, validasi sesi, dan pencegahan manipulasi client harus ditentukan pada desain mekanisme pencatatan Play History tersendiri. RLS tetap membatasi bahwa record hanya dibuat atas identitas pengguna yang sesuai.

## 7. Cross-table Ownership Rules

1. `playlist_songs` harus mengikuti kepemilikan row parent `playlists`.
2. `favorites` dan `play_history` harus menggunakan user ID yang sama dengan identitas Auth aktif.
3. Catalog tables tidak memiliki ownership user; hak write berasal dari role Admin tepercaya.
4. `users` hanya memperlihatkan profil sendiri, bukan semua row kepada Admin.
5. Tidak ada akses otomatis Admin lintas data personal.
6. Foreign key dan referential actions tetap menjadi lapisan integritas terpisah dari RLS.

## 8. RLS and SQL Privilege Boundary

RLS tidak menggantikan SQL privileges. Sebelum implementasi, task harus memeriksa:
- Role database/API yang memiliki privilege terhadap tabel dan operasi.
- RLS enabled pada seluruh tabel yang terekspos.
- Apakah FORCE ROW LEVEL SECURITY diperlukan untuk threat model dan role pemilik tabel.
- Bypass RLS yang dimiliki service-role/privileged roles dan pembatasan penggunaannya.
- Privilege function helper dan kemungkinan privilege escalation.
- Akses trigger provisioning T-12F agar tetap berjalan tanpa membuka INSERT publik pada `users`.
- Hak update kolom `users` agar role tidak dapat dimodifikasi pemilik.
- Policy `USING` dan `WITH CHECK` untuk operasi yang mengubah row.
- Tidak ada policy permissive lain yang tanpa sengaja memperluas akses.

Tidak ada keputusan implementasi privilege atau FORCE RLS yang dibuat oleh dokumen ini.

## 9. Security Risks and Mitigations

| Risiko | Persyaratan mitigasi |
|---|---|
| User memalsukan user_id | Ownership harus dibandingkan dengan `auth.uid()` |
| User mengirim role=admin | Role tidak diambil dari metadata/client |
| Admin helper menyebabkan recursive RLS | Rancang helper tepercaya dan uji recursion/privilege |
| UPDATE users mengubah role | Batasi kolom melalui privilege atau mekanisme tepercaya |
| playlist_songs memakai playlist_id milik orang lain | Periksa ownership parent playlist |
| User memasukkan play_history untuk user lain | Ikat identitas record ke Auth user aktif |
| Client memalsukan threshold playback | Enforcement D-13 melalui mekanisme tepercaya |
| Policy permissive lain memperluas akses | Audit seluruh policy gabungan per tabel |
| Service role melewati RLS | Secret hanya server-side; tidak di APK/repo |
| Trigger provisioning terblokir RLS | Uji privilege dan transaksi provisioning secara terpisah |

## 10. Verification Plan for Future Implementation

Pengujian wajib dilakukan pada project development dengan akun dan data uji yang disetujui:

1. Anonymous request tidak dapat membaca katalog.
2. Authenticated user dapat membaca songs, artists, albums, dan genres.
3. User biasa tidak dapat INSERT/UPDATE/DELETE katalog.
4. Admin dapat menulis katalog sesuai constraint.
5. User hanya dapat SELECT row profilnya.
6. User tidak dapat membaca profil user lain.
7. User tidak dapat mengubah role sendiri atau profil user lain.
8. Provisioning trigger tetap dapat membuat profil melalui jalur tepercaya.
9. User hanya dapat membaca/mengelola playlist miliknya.
10. User tidak dapat membuat playlist dengan user_id orang lain.
11. User tidak dapat membaca atau mengubah playlist_songs pada playlist orang lain.
12. User hanya dapat mengelola favorites miliknya.
13. User hanya dapat membaca play_history miliknya.
14. User tidak dapat UPDATE atau DELETE play_history melalui aplikasi.
15. User tidak dapat memasukkan play_history untuk user lain.
16. Admin tidak otomatis dapat membaca data personal pengguna lain.
17. Uji kombinasi policy untuk mendeteksi policy permissive yang memperluas akses.
18. Uji akses langsung melalui Supabase API, bukan hanya UI Android.

Bukti penerimaan harus mencakup migration yang direview, policy inventory, hasil pengujian positif dan negatif, serta pemeriksaan privilege. Screenshot UI saja tidak cukup untuk membuktikan RLS.

## 11. Open Decisions Before Implementation

| ID | Keputusan yang dibutuhkan | Status |
|---|---|---|
| G-01 | Mekanisme helper/claim untuk pemeriksaan role Admin yang aman dari recursion | TBD |
| G-02 | Function owner, privilege model, search_path, dan EXECUTE grants | TBD |
| G-03 | Column-level privilege atau mekanisme update profil non-role | TBD |
| G-04 | Keputusan FORCE ROW LEVEL SECURITY per tabel dan role | TBD |
| G-05 | Mekanisme tepercaya untuk insert Play History dan enforcement D-13 | TBD |
| G-06 | Daftar database/API roles dan privilege minimum per tabel | TBD |
| G-07 | Audit policy yang sudah ada pada project development sebelum implementasi | TBD |

Penyelesaian TBD tidak boleh mengubah keputusan yang sudah disetujui tanpa persetujuan PM dan Project Owner.

## 12. Acceptance Criteria T-12G

- [ ] Sembilan tabel tercakup dalam policy matrix.
- [ ] Katalog SELECT hanya untuk authenticated users.
- [ ] Katalog INSERT/UPDATE/DELETE hanya Admin.
- [ ] Profil users hanya dapat dibaca pemilik.
- [ ] User tidak dapat menaikkan role atau mengubah profil pengguna lain.
- [ ] Playlist dan playlist_songs memeriksa ownership dengan benar.
- [ ] Favorites owner-only.
- [ ] Play History owner-only, tidak dapat diubah/dihapus melalui aplikasi.
- [ ] Admin tidak otomatis memperoleh akses ke data personal.
- [ ] RLS dibedakan secara jelas dari SQL privileges, constraints, dan validasi bisnis.
- [ ] Risiko helper recursion, privilege escalation, dan policy overlap dicatat.
- [ ] TBD implementasi terdokumentasi.
- [ ] Tidak ada SQL policy, migration, atau perubahan Supabase dibuat/dijalankan.

## 13. PM Disposition and Authorization Boundary

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026). Unresolved TBDs and implementation gates remain; acceptance does not authorize implementation.

Dokumen ini hanya spesifikasi desain. Pembuatan atau eksekusi policy SQL, function helper, migration, perubahan privilege, pengujian yang mengubah data Supabase, atau deployment memerlukan task implementasi tersendiri dan persetujuan Project Owner.

## 14. Riwayat Dokumen

| Versi | Keterangan |
|---|---|
| v0.1 | Draft awal spesifikasi RLS untuk review Project Owner |


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.
