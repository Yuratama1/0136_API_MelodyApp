# T-11B — Backend Database Design

**Status:** ACCEPTED sebagai baseline desain backend  
**Batas:** Persetujuan desain saja; bukan izin implementasi atau SQL migration.

## 1. Overview

Dokumen ini menetapkan baseline desain PostgreSQL Supabase untuk sembilan tabel Melody, integritas relasi, deletion policy, integrasi Supabase Auth, dan rancangan RLS. Acuan yang tersedia adalah SRS **Melody_SRS_0136_v0.1**; briefing menyatakan versi ini masih menunggu review akademik. Tidak ada SRS v0.2 yang diasumsikan.

Rancangan RLS mengikuti keputusan PM yang dicatat pada T-11E. Kebijakan belum diterapkan atau diverifikasi pada Supabase.

## 2. Reference Requirements

- SRS v0.1 §5.3 p.70: NFR-04–NFR-10 (Auth, JWT, RLS, ownership, secret, role Admin, TLS/validasi).
- SRS v0.1 §§6.1–6.4 pp.71–72: tabel, relasi/integritas, deletion policy, file storage.
- SRS v0.1 Appendix B.6 p.85: ERD; B.7 pp.86–89: data dictionary.
- Audit T-11A: repository hanya memiliki README tracked; belum ada schema, migration, RLS, konfigurasi Auth/Storage, atau implementasi yang dapat diverifikasi.
- README baris 53–76: daftar entitas dan prinsip keamanan, bukan bukti implementasi.

## 3. Database Architecture

- PostgreSQL pada Supabase sebagai database relasional.
- Supabase Auth menjadi sumber akun. Tabel `users` menyimpan profil/role aplikasi dan `users.id` sama dengan `auth.users.id`.
- ID tabel menggunakan database-generated UUID; fungsi PostgreSQL/default spesifik tetap TBD. `users.id` identik dengan `auth.users.id`.
- RLS harus aktif pada tabel yang diekspos melalui API. Service role tidak digunakan oleh aplikasi Android.
- Strategi index tambahan query-driven; index unik/PK dipertahankan. Detail index tetap ditentukan berdasarkan query dan pengukuran. Bucket terpisah per kategori; nama bucket serta detail URL tertentu masih TBD.
- `playlists.cover_path` adalah path lokal Android. Storage memisahkan Catalog Audio (private), Album Artwork (public), dan Artist Images (public); playlist cover tidak masuk Storage.

## 4. ERD

```mermaid
erDiagram
  AUTH_USERS ||--|| USERS : id
  USERS ||--o{ PLAYLISTS : owns
  USERS ||--o{ FAVORITES : marks
  USERS ||--o{ PLAY_HISTORY : records
  ARTISTS ||--o{ SONGS : primary_artist
  ARTISTS ||--o{ ALBUMS : artist
  ALBUMS ||--o{ SONGS : contains_artist_matched_by_composite_FK
  GENRES o|--o{ SONGS : classifies
  PLAYLISTS ||--o{ PLAYLIST_SONGS : contains
  SONGS ||--o{ PLAYLIST_SONGS : appears_in
  SONGS ||--o{ FAVORITES : favorited
  SONGS ||--o{ PLAY_HISTORY : played
```

ERD bersifat konseptual. Kecocokan artist Song dan Album ditegakkan oleh composite foreign key yang menghubungkan pasangan album dan artist pada Song ke pasangan album dan artist pada Album (§6–7).

## 5. Table Design

| Tabel | Atribut dan rancangan |
|---|---|
| `users` | `id UUID NOT NULL PK` sama dengan Auth ID; `display_name TEXT NOT NULL`; `avatar TEXT NULL`; `role TEXT NOT NULL` hanya `user`/`admin`; `created_at TIMESTAMPTZ NOT NULL`. Default role `user` dan timestamp now() adalah rancangan SRS. |
| `songs` | `id UUID PK`; `title TEXT NOT NULL`; `artist_id UUID NOT NULL FK`; `album_id UUID NULL FK`; `genre_id UUID NULL FK`; `duration INTEGER NOT NULL CHECK > 0` (milliseconds; D-01); `audio_path TEXT NOT NULL`; `external_id TEXT NULL`; `created_at TIMESTAMPTZ NOT NULL`. Tanpa `cover_path`. |
| `artists` | `id UUID PK`; `name TEXT NOT NULL`, unik case-insensitive; `bio TEXT NULL`; `image_path TEXT NULL`. |
| `albums` | `id UUID PK`; `title TEXT NOT NULL`; `artist_id UUID NOT NULL FK`; `release_year INTEGER NULL` (1900–2100 inklusif bila terisi; D-03); `cover_path TEXT NULL`; unik `(artist_id,title)`. |
| `genres` | `id UUID PK`; `name TEXT NOT NULL`, unik case-insensitive; `description TEXT NULL`. |
| `playlists` | `id UUID PK`; `user_id UUID NOT NULL FK`; `name TEXT NOT NULL`; `description TEXT NULL`; `cover_path TEXT NULL` (path lokal Android). Playlist boleh kosong dan nama boleh sama. |
| `playlist_songs` | `playlist_id UUID NOT NULL FK`; `song_id UUID NOT NULL FK`; `added_at TIMESTAMPTZ NOT NULL`; `position INTEGER NOT NULL CHECK > 0`; PK `(playlist_id,song_id)`. |
| `favorites` | `user_id UUID NOT NULL FK`; `song_id UUID NOT NULL FK`; PK `(user_id,song_id)`. |
| `play_history` | `id UUID NOT NULL PK`; `user_id UUID NOT NULL FK`; `song_id UUID NOT NULL FK`; `played_at TIMESTAMPTZ NOT NULL`. Record berulang diperbolehkan. |

## 6. Primary Key and Foreign Key

| Constraint | Referensi | On delete |
|---|---|---|
| `users.id` | `auth.users.id` | CASCADE |
| `playlists.user_id` | `users.id` | CASCADE |
| `favorites.user_id` | `users.id` | CASCADE |
| `play_history.user_id` | `users.id` | CASCADE |
| `songs.artist_id` | `artists.id` | RESTRICT |
| `albums.artist_id` | `artists.id` | RESTRICT |
| `albums.(id,artist_id)` | pasangan target unik untuk FK komposit Song | — |
| `songs.(album_id,artist_id)` | `albums.(id,artist_id)`; hanya berlaku saat `album_id` non-NULL | SET NULL pada `album_id` saat Album dihapus |
| `songs.genre_id` | `genres.id` | SET NULL |
| `playlist_songs.playlist_id` | `playlists.id` | CASCADE |
| `playlist_songs.song_id` | `songs.id` | CASCADE |
| `favorites.song_id` | `songs.id` | CASCADE |
| `play_history.song_id` | `songs.id` | RESTRICT |

ID tabel utama database-generated UUID; fungsi/default spesifik TBD. PK UUID tunggal digunakan untuk tabel utama; `playlist_songs` dan `favorites` memakai PK komposit sesuai SRS. Untuk Album, pasangan `(id,artist_id)` menjadi target key unik bagi composite FK Song. Composite FK `(songs.album_id,songs.artist_id) -> albums.(id,artist_id)` menjamin primary artist Song cocok dengan artist Album saat Song memiliki Album. `album_id` nullable sehingga Song tanpa Album tetap valid; saat Album dihapus, SET NULL pada `album_id` mempertahankan artist Song.

## 7. Constraints and Data Integrity

- NOT NULL mengikuti §5. CHECK membatasi `users.role` ke `user` atau `admin`, `songs.duration > 0` milliseconds (D-01), `albums.release_year` ke 1900–2100 inklusif bila tidak NULL (D-03), dan `playlist_songs.position > 0`.
- Artist dan Genre unik case-insensitive. B.7 menyebut rancangan unique index pada `lower(name)`; bentuk fisik index tetap perlu konfirmasi.
- Album unik pada `(artist_id,title)`. SRS tidak menyatakan keunikan case-insensitive untuk title album.
- Playlist tidak memiliki UNIQUE pada name. PK junction mencegah song duplikat dalam playlist; PK favorites mencegah favorite duplikat. Play history tidak diberi uniqueness sehingga pemutaran berulang tersimpan.
- **Keputusan PM diterapkan:** kecocokan Artist Song/Album menggunakan composite FK. Album menyediakan pasangan target unik `(id,artist_id)`; Song mereferensikan pasangan `(album_id,artist_id)`. Referential action saat Album dihapus harus mengosongkan `album_id` sambil mempertahankan `artist_id`; pasangan target unik diperlukan karena FK merujuk dua kolom. Detail deklarasi SQL belum dibuat.

## 8. Deletion Policy

| Penghapusan | Perilaku dan dampak |
|---|---|
| User | CASCADE menghapus playlist, favorite, dan play history milik user; penghapusan Auth terkait menghapus profil. |
| Artist | RESTRICT jika masih direferensikan Song atau Album; data turunan perlu ditangani lebih dahulu. |
| Album | SET NULL pada Song terkait; Song tetap ada tanpa album. |
| Genre | SET NULL pada Song terkait; Song tetap ada tanpa genre. |
| Playlist | CASCADE hanya pada `playlist_songs`; Song katalog tetap ada. |
| Song | CASCADE pada `playlist_songs` dan `favorites`; RESTRICT jika memiliki play history. |

## 9. Supabase Auth Integration

- Auth mengelola akun; ID profil harus identik dengan `auth.users.id`. Email tidak disalin ke `users` menurut B.7.
- **Provisioning trigger (keputusan PM):** database trigger tepercaya berjalan setelah akun baru dibuat pada `auth.users`, lalu membuat satu row `public.users` dengan `id` yang sama persis dengan ID Auth dan role awal `user`. Trigger berjalan di sisi database dengan hak/ownership tepercaya, bukan berdasarkan role yang dikirim klien. Trigger ini adalah rancangan dokumenter, belum dibuat/dijalankan.

**Klarifikasi Sumber `display_name` dan Perilaku Provisioning Profil**

1. Nilai `display_name` harus berasal dari data signup yang telah divalidasi atau mekanisme tepercaya yang disepakati.
2. Implementasi tidak boleh mengasumsikan atau menambahkan nama kolom baru pada Supabase Auth maupun tabel `users` tanpa keputusan desain lebih lanjut.
3. Apabila nilai `display_name` tidak tersedia, kosong, atau tidak valid, proses provisioning profil harus gagal secara terkendali. Sistem tidak boleh membuat profil dengan nilai yang melanggar constraint `NOT NULL`.
4. Perilaku kegagalan signup dan provisioning harus konsisten. Jika provisioning profil gagal, akun tidak boleh dianggap berhasil terdaftar sebagai pengguna aplikasi yang siap digunakan.
5. Sumber D-16: form signup Android mengirim display name melalui Supabase Auth signup metadata; provisioning tepercaya memvalidasi nilai wajib 3–50 karakter, trim tepi, tidak kosong setelah trim, Unicode, huruf/angka/spasi/tanda baca umum. Tidak ada fallback email atau placeholder dan tidak ada kolom baru. Detail aturan karakter tetap TBD. Jika tidak valid, provisioning gagal terkendali dan akun tidak dianggap siap.
- Signup publik tidak boleh mengatur Admin. Role awal `user`; perubahan role hanya melalui mekanisme terotorisasi.
- Verifikasi email wajib; Custom SMTP, password reset, email change confirmation aktif, dan anonymous sign-in nonaktif. Provider SMTP, domain dan redirect configuration masih TBD (D-10). JWT access/refresh melalui Supabase Auth menurut NFR-05.
- Service role key tidak boleh disimpan di APK atau repository publik. Admin pertama ditetapkan manual oleh pemilik project lewat mekanisme administratif Supabase Dashboard pada akun yang sudah terdaftar dan terverifikasi; role tidak dapat diubah melalui signup publik.

## 10. RLS Policy Matrix

Ini rancangan desain yang diterima, bukan policy aktif atau konfigurasi terverifikasi. Semua tabel yang diakses melalui API perlu RLS. Kebijakan memakai `auth.uid()` untuk ownership dan role yang berasal dari sumber tepercaya; metadata signup tidak dipercaya untuk menetapkan Admin.

| Tabel | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| `users` | User hanya membaca row miliknya (`id = auth.uid()`); Admin tidak mendapat akses profil lain. | Trigger provisioning tepercaya setelah insert Auth; client tidak membuat row/role Admin. | User hanya field profil non-role miliknya; role tidak dapat dinaikkan sendiri. Perubahan role melalui mekanisme berwenang. | Tidak melalui aplikasi; penghapusan akun Auth menjalankan cascade. |
| `songs` | Semua user terautentikasi boleh membaca katalog. | Admin saja. | Admin saja. | Admin saja, tetap tunduk RESTRICT play_history. |
| `artists` | Semua user terautentikasi boleh membaca katalog. | Admin saja. | Admin saja. | Admin saja; RESTRICT bila direferensikan. |
| `albums` | Semua user terautentikasi boleh membaca katalog. | Admin saja. | Admin saja. | Admin saja; Song menjadi tanpa album (SET NULL pada album_id). |
| `genres` | Semua user terautentikasi boleh membaca katalog. | Admin saja. | Admin saja. | Admin saja; Song menjadi tanpa genre. |
| `playlists` | Pemilik saja (`user_id = auth.uid()`). | User hanya untuk dirinya. | Pemilik; tidak boleh mengubah ownership. | Pemilik saja. |
| `playlist_songs` | Hanya jika playlist induk milik user. | Hanya pada playlist milik user dan Song valid. | Pemilik playlist saja; posisi tunduk constraint. | Pemilik playlist saja. |
| `favorites` | Pemilik saja. | User hanya untuk dirinya. | Tidak diperlukan; relasi dapat dihapus lalu dibuat ulang bila perlu. | Pemilik saja. |
| `play_history` | Pemilik saja; Admin tidak otomatis melihat. | User hanya untuk dirinya; record dibuat setelah threshold D-13 terpenuhi. | Tidak diizinkan melalui aplikasi. | Tidak diizinkan melalui aplikasi; retention sampai akun dihapus, tanpa auto-delete berdasarkan umur. |

Policy junction harus memeriksa kepemilikan playlist induk, bukan hanya nilai `playlist_id` dari client. Keputusan PM menetapkan katalog dapat dibaca semua user terautentikasi dan profil hanya dapat dibaca pemilik. RLS write katalog tetap Admin-only. Hak Admin tidak meluas ke data personal.

## 11. Security and Storage Considerations

- RLS dan constraint database menyelesaikan masalah berbeda; keduanya diperlukan. Policy data personal membatasi ownership, dan role tidak dapat dinaikkan melalui signup.
- Admin katalog tidak otomatis mendapatkan akses ke playlist, favorite, atau history privat. Service role key tidak berada di client/repository.
- Storage bucket terpisah: Catalog Audio private, Album Artwork public, Artist Images public (D-05, D-08). Upload/update/delete diotorisasi Admin; private audio dibaca melalui autentikasi dan Storage RLS.
- URL strategy: Signed URL untuk audio, public URL untuk artwork/artist image; Android menggunakan Supabase Kotlin SDK. Object path disimpan sebagai referensi dan Signed URL tidak disimpan permanen (D-09).
- Ukuran per file: MP3 20 MB, WAV 50 MB, album artwork 5 MB, artist image 5 MB. Audio bucket perlu mendukung 50 MB; MP3 divalidasi khusus pada 20 MB; file di atas 6 MB menggunakan resumable upload (D-06). Kapasitas Storage/bandwidth dipantau.
- Allowlist MIME: `audio/mpeg`, `audio/wav`, `image/jpeg`, `image/png`, `image/webp`; validasi MIME, ekstensi dan isi, tanpa wildcard (D-07).
- Masa berlaku Signed URL/refresh, nama bucket, akses baca audio detail, dan cleanup objek tak terpakai masih TBD. Tidak ada Storage configuration yang dibuat atau diverifikasi oleh dokumen desain ini.
- Audit tidak memeriksa project Supabase live; dokumen ini tidak membuktikan konfigurasi deployment.

## 12. Unresolved TBD

Keputusan teknis D-01–D-17 dicatat terkonsolidasi dalam `T-11E_Backend_Technical_Decision_Register.md`; keputusan tersebut bukan izin implementasi. TBD yang tersisa:

1. Fungsi PostgreSQL spesifik untuk UUID default.
2. Nama final tiga Storage bucket.
3. Detail akses baca audio private.
4. Masa berlaku Signed URL dan strategi refresh.
5. Penyedia Custom SMTP dan konfigurasi domain pengirim.
6. Mekanisme implementasi rate limiting MusicBrainz terpusat.
7. Cache TTL MusicBrainz dan batas retry.
8. Definisi sesi playback dan detail penghitungan waktu saat seek.
9. Dataset, endpoint, dan durasi benchmark final.
10. Detail validasi karakter display name.
11. Prosedur operasional penetapan Admin pertama.
12. Kebijakan cleanup Storage untuk file yang tidak lagi direferensikan.

D-01 sampai D-17 tidak mengubah SRS v0.1. Tidak ada izin implementasi yang diberikan oleh penerimaan T-11B/T-11C atau persetujuan register keputusan.

## 13. Design Risks

1. SRS v0.1 masih menunggu review akademik.
2. Composite FK membutuhkan pasangan target unik pada Album dan penanganan SET NULL yang mempertahankan artist_id.
3. Trigger provisioning harus menjaga ID Auth sama dengan users.id dan transaksi signup konsisten; detail display_name/error flow perlu divalidasi saat desain implementasi.
4. Admin pertama harus ditetapkan melalui jalur manual yang berwenang; prosedur operasional belum dirinci.
5. FK RESTRICT pada play history dapat menghalangi penghapusan Song sampai retensi/penghapusan administratif diputuskan.
6. Cover Playlist lokal tidak tersinkron antarperangkat, sesuai SRS.
7. Storage lifecycle, akses, validasi, dan cleanup belum spesifik untuk desain operasional final.

## 14. PM Decisions and Revision Summary

Enam keputusan resmi PM yang diterapkan dalam revisi ini:

1. Kecocokan Artist–Song–Album menggunakan composite foreign key.
2. Semua user terautentikasi dapat membaca `songs`, `artists`, `albums`, dan `genres`; penulisan katalog hanya Admin.
3. User hanya dapat membaca profilnya sendiri.
4. Trigger database tepercaya memprovision profil setelah signup; `users.id` mengikuti `auth.users.id`.
5. Admin pertama ditetapkan manual melalui mekanisme berwenang, bukan registrasi publik.
6. User tidak dapat menghapus individual Play History melalui aplikasi; retensi dan penghapusan administratif tetap TBD.

**Pemeriksaan konsistensi SRS v0.1:** rancangan tetap menggunakan sembilan entitas dan atribut B.7; tidak menambah/mengurangi kolom, entitas, fitur, atau scope. Composite FK adalah mekanisme teknis untuk menegakkan aturan relasi §6.2 tanpa mengubah SRS. Deletion policy §6.3 tetap dipertahankan, termasuk SET NULL album, CASCADE relasi playlist/favorite, dan RESTRICT play_history. Role, ownership, storage mapping, serta batasan file tetap mengikuti §5.3, §6.4 dan B.7. SRS tidak diedit.

Belum ada SQL, migration, konfigurasi Supabase, deployment, commit, atau push yang dibuat/dilakukan.

## Bukti repository dan kondisi kerja

Baseline desain ini telah diterima; keputusan D-01–D-17 dikonsolidasikan pada T-11E. Penyelarasan ini dokumentatif saja, tidak mengubah SRS, tidak menjalankan SQL, membuat migration, mengubah konfigurasi/database/deployment, atau melakukan commit/push.
