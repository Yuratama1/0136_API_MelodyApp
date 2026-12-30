# T-12E — Database Constraints, Composite FK, and Index Strategy

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** Design specification only; no SQL migration or database implementation  
**Governing baseline:** SRS Melody v0.1 (locked), T-11B, T-11E, approved decisions D-18–D-28, and T-12D Data Dictionary

## 1. Tujuan

Dokumen ini mengonsolidasikan spesifikasi constraint integritas dan strategi physical index untuk sembilan tabel Melody. Dokumen menjadi dasar review sebelum task implementasi constraint/index disusun secara terpisah.

## 2. Batas dan Prinsip

1. SRS v0.1 tetap terkunci dan tidak diubah.
2. T-11B tetap menjadi baseline desain database.
3. T-12D menjadi inventaris kolom dan data dictionary; status penerimaan finalnya tetap mengikuti keputusan Project Owner pada PR #2.
4. Tidak menambah/mengurangi tabel, kolom, relasi, atau fitur.
5. Constraint menjaga validitas data; RLS mengatur akses. Keduanya tidak saling menggantikan.
6. Index tambahan bersifat query-driven. Tidak dibuat hanya karena kolom merupakan FK.
7. Dokumen ini tidak memberi izin menjalankan SQL, membuat migration, mengubah Supabase, atau deployment.
8. Perubahan desain memerlukan persetujuan PM dan Project Owner.

## 3. Referensi Keputusan

| Referensi | Ketentuan yang digunakan |
|---|---|
| T-11B | Sembilan tabel, PK/FK, composite FK Song–Album–Artist, deletion policy |
| T-11E D-01 | `songs.duration` INTEGER milliseconds dan positif |
| T-11E D-03 | `albums.release_year` NULL atau 1900–2100 inklusif |
| T-11E D-04 | Query-driven index; pertahankan PK/UNIQUE; hindari index duplikat |
| T-11E D-16 | Display name 3–50 karakter, trim, tidak kosong |
| D-18 | Database-generated UUID memakai `gen_random_uuid()`; `users.id` tetap sama dengan Auth ID |
| D-21 | Index tambahan query-driven |
| D-23 | Baseline awal hanya PK/UNIQUE dan unique Artist/Genre; tidak ada index tambahan tanpa bukti query |
| D-27 | Nama tabel plural snake_case |

## 4. Constraint Inventory

### 4.1 Primary Key dan Unique Constraint

| Tabel | Key/constraint | Spesifikasi |
|---|---|---|
| users | PK | `id` |
| songs | PK | `id` |
| artists | PK | `id` |
| artists | Unique case-insensitive | Keunikan `lower(name)` |
| albums | PK | `id` |
| albums | Unique | `(artist_id, title)` |
| albums | Unique composite target | `(id, artist_id)`, sebagai referenced key composite FK Song |
| genres | PK | `id` |
| genres | Unique case-insensitive | Keunikan `lower(name)` |
| playlists | PK | `id` |
| playlist_songs | Composite PK | `(playlist_id, song_id)` |
| favorites | Composite PK | `(user_id, song_id)` |
| play_history | PK | `id` |

Catatan:
- Keunikan Artist dan Genre case-insensitive mengikuti T-11B/SRS B.7.
- Keunikan Album hanya pada pasangan `(artist_id, title)`; tidak diasumsikan case-insensitive.
- `albums(id, artist_id)` memerlukan unique target pair agar dapat direferensikan oleh composite FK.
- Tidak ada UNIQUE pada `playlists.name` atau `play_history` untuk mengizinkan nama playlist berulang dan riwayat pemutaran berulang.

### 4.2 CHECK Constraint

| Tabel | Kolom | Aturan |
|---|---|---|
| users | role | Hanya `user` atau `admin` |
| songs | duration | INTEGER dan > 0; unit milliseconds |
| albums | release_year | NULL atau antara 1900 dan 2100 inklusif |
| playlist_songs | position | INTEGER dan > 0 |

Validasi `display_name` D-16: wajib, 3–50 karakter, trim spasi awal/akhir, tidak kosong setelah trim, mendukung Unicode, huruf/angka/spasi/tanda baca umum. Detail karakter tanda baca yang tepat tetap TBD; jangan mengarang allowlist karakter pada tahap ini.

### 4.3 NOT NULL dan Defaults

NOT NULL mengikuti T-12D Data Dictionary dan T-11B. Default yang telah ditetapkan dalam baseline:

| Kolom | Default/aturan |
|---|---|
| ID tabel utama selain users | Database-generated UUID melalui `gen_random_uuid()` (D-18) |
| users.id | Tidak dibuat independen; harus identik dengan `auth.users.id` |
| users.role | `user` untuk provisioning signup tepercaya |
| users.created_at | `now()` |
| songs.created_at | `now()` |
| playlist_songs.added_at | `now()` |
| play_history.played_at | `now()` |

Default timestamp di atas tidak mengubah hak akses atau ownership. Client tidak boleh menentukan role Admin melalui signup.

## 5. Foreign Key dan Referential Actions

| Child | Kolom child | Parent | On delete |
|---|---|---|---|
| users | id | auth.users(id) | CASCADE |
| playlists | user_id | users(id) | CASCADE |
| favorites | user_id | users(id) | CASCADE |
| play_history | user_id | users(id) | CASCADE |
| songs | artist_id | artists(id) | RESTRICT |
| albums | artist_id | artists(id) | RESTRICT |
| songs | genre_id | genres(id) | SET NULL |
| playlist_songs | playlist_id | playlists(id) | CASCADE |
| playlist_songs | song_id | songs(id) | CASCADE |
| favorites | song_id | songs(id) | CASCADE |
| play_history | song_id | songs(id) | RESTRICT |

### 5.1 Composite Foreign Key Song–Album–Artist

Spesifikasi relasi:

- Parent key: `albums(id, artist_id)`, dengan unique constraint pada pasangan tersebut.
- Child key: `songs(album_id, artist_id)`.
- Relasi menjamin Artist pada Song sama dengan Artist pada Album yang dipilih.
- `songs.album_id` nullable; Song tanpa Album tetap valid.
- Ketika Album dihapus, hanya `songs.album_id` yang menjadi NULL; `songs.artist_id` harus tetap dipertahankan.

**Catatan implementasi penting:** referential action harus secara eksplisit menargetkan kolom `album_id` untuk SET NULL, bukan mengosongkan pasangan child secara keseluruhan. Bentuk deklarasi SQL belum ditetapkan di dokumen ini dan harus diuji pada task implementasi terpisah.

## 6. Deletion Policy Consistency

| Penghapusan | Dampak yang harus dijaga |
|---|---|
| Auth user | Profil users dan data personal terkait terhapus melalui CASCADE sesuai baseline |
| Artist | Ditolak jika masih direferensikan Song atau Album (RESTRICT) |
| Album | Song tetap ada; album_id menjadi NULL dan artist_id tetap |
| Genre | Song tetap ada; genre_id menjadi NULL |
| Playlist | Hanya playlist_songs milik playlist yang terhapus |
| Song | playlist_songs dan favorites terkait terhapus; penghapusan ditolak jika masih ada play_history |

Constraint tidak boleh mengubah kebijakan retensi Play History D-12 atau threshold pencatatan D-13.

## 7. Physical Index Strategy

### 7.1 Index yang menjadi baseline

Index yang berasal dari PK dan UNIQUE tetap dipertahankan. Secara konseptual meliputi:

1. Primary key seluruh tabel.
2. Unique case-insensitive Artist pada `lower(artists.name)`.
3. Unique case-insensitive Genre pada `lower(genres.name)`.
4. Unique Album pada `(artist_id, title)`.
5. Unique target pair Album pada `(id, artist_id)`.
6. Primary key komposit `playlist_songs(playlist_id, song_id)`.
7. Primary key komposit `favorites(user_id, song_id)`.

Unique target pair Album merupakan kebutuhan integritas composite FK, bukan optimasi query opsional.

### 7.2 Index tambahan yang belum disetujui

Tidak ada index tambahan yang ditetapkan pada tahap ini. Kandidat seperti FK `songs.artist_id`, `songs.album_id`, `songs.genre_id`, `playlists.user_id`, `play_history.user_id`, `play_history.song_id`, atau kolom urutan playlist tidak otomatis dibuat.

Setiap usulan index tambahan harus menyertakan:
- Query aktual atau pola query yang terukur.
- Kolom filter, join, sort, dan urutan akses.
- Frekuensi/volume penggunaan yang relevan.
- Rencana pengukuran sebelum dan sesudah.
- Pertimbangan biaya write/storage dan potensi duplikasi dengan index yang sudah ada.

### 7.3 Prinsip menghindari index duplikat

- Jangan membuat index yang menduplikasi PK atau UNIQUE index.
- Periksa urutan kolom pada composite index; index dengan kolom sama tetapi urutan berbeda tidak otomatis ekuivalen.
- Jangan menganggap setiap FK wajib memiliki index tersendiri.
- Pertimbangkan kebutuhan referential action dan pola query sebelum menambahkan index.
- Keputusan index tambahan dicatat dan disetujui sebelum implementasi.

## 8. Hubungan Constraint, RLS, dan Storage

- Constraint/foreign key memastikan integritas relasional.
- RLS membatasi operasi berdasarkan Auth identity dan role tepercaya.
- Catalog read hanya untuk user terautentikasi; write katalog Admin-only sesuai T-11B.
- Data playlist, favorites, dan play_history tetap owner-only sesuai RLS matrix T-11B.
- Storage policy tetap mengikuti D-08 dan desain T-11B; tidak diubah oleh T-12E.

## 9. Risiko dan Hal yang Perlu Diuji Saat Implementasi

1. Composite FK dengan nullable `album_id` harus mengizinkan Song tanpa Album.
2. Penghapusan Album harus mengosongkan hanya `album_id`, bukan `artist_id`.
3. Artist/Genre harus menolak duplikasi yang berbeda kapitalisasi.
4. Album harus menolak pasangan artist/title duplikat.
5. Release year NULL harus diterima; nilai di luar 1900–2100 ditolak.
6. Duration nol/negatif harus ditolak.
7. Position nol/negatif harus ditolak.
8. Role di luar `user`/ `admin` harus ditolak.
9. Penghapusan Song dengan play_history harus ditolak.
10. Index tambahan tidak dibuat tanpa bukti query dan review.

## 10. Acceptance Criteria T-12E

- [ ] Sembilan tabel dan inventaris kolom tetap sesuai SRS v0.1/T-12D.
- [ ] Seluruh PK, UNIQUE, CHECK, NOT NULL, dan FK terinventarisasi.
- [ ] Composite FK menjamin kecocokan Artist Song dan Album.
- [ ] SET NULL hanya berlaku pada `songs.album_id`.
- [ ] Referential actions konsisten dengan T-11B.
- [ ] UUID default konsisten dengan D-18.
- [ ] Timestamp defaults konsisten dengan SRS B.7 dan T-12D.
- [ ] Strategi index mengikuti D-04/D-21/D-23.
- [ ] Tidak ada index tambahan tanpa bukti kebutuhan.
- [ ] Tidak ada perubahan SRS, tabel, kolom, atau scope.
- [ ] Dokumen menyatakan dengan jelas bahwa belum ada implementasi SQL/migration.

## 11. PM Disposition dan Authorization Boundary

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026). Unresolved TBDs and implementation gates remain; acceptance does not authorize implementation. Dokumen tetap tunduk pada pemeriksaan konsistensi dan verifikasi implementasi pada task terpisah.

**Tidak termasuk otorisasi:** membuat/menjalankan SQL, membuat migration, mengubah schema/constraint/index/RLS/Storage/Auth pada Supabase, deployment, atau mengubah aplikasi Android. Semua pekerjaan implementasi harus menjadi task terpisah dan memperoleh persetujuan Project Owner.

## 12. Riwayat Dokumen

| Versi | Keterangan |
|---|---|
| v0.1 | Draft awal spesifikasi constraint dan index strategy untuk review Project Owner |


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.
