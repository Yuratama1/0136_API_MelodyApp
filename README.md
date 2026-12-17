# Melody API & Backend

Dokumentasi backend dan aset basis data untuk **Melody**, aplikasi katalog dan pemutar musik berbasis mobile.

> Repository ini berisi dokumentasi backend, definisi basis data, spesifikasi API, kebijakan keamanan, dan dokumentasi penyimpanan file. Platform backend yang telah dipilih untuk Melody adalah **Supabase**. Repository ini bukan server Express.js yang berdiri sendiri.

## Gambaran Umum Proyek

Melody adalah aplikasi Android yang dibangun menggunakan Kotlin dan Jetpack Compose. Aplikasi ini menyediakan fitur autentikasi pengguna, penelusuran dan pengelolaan katalog musik, playlist, favorit, pencarian, serta pemutaran audio.

Aplikasi mobile berkomunikasi dengan backend melalui layanan Supabase:

- **Supabase Auth** — autentikasi pengguna dan pengelolaan sesi.
- **Supabase REST API (PostgREST)** — akses data dan pertukaran respons JSON.
- **PostgreSQL** — basis data relasional utama.
- **Row Level Security (RLS)** — kebijakan pengaturan hak akses data di sisi backend.
- **Supabase Storage** — penyimpanan file audio katalog dan gambar.

Aplikasi Android menggunakan arsitektur MVVM dan Repository Pattern yang telah disetujui. Pencarian metadata musik publik ditangani secara terpisah melalui MusicBrainz API. MusicBrainz bukan sumber basis data utama Melody dan tidak digunakan untuk streaming audio.

## Ruang Lingkup Repository

Repository ini direncanakan untuk menyimpan:

| Direktori | Fungsi |
|---|---|
| `docs/` | Dokumentasi arsitektur backend dan spesifikasi API |
| `database/` | Skema PostgreSQL, migrasi, dan kebijakan RLS |
| `storage/` | Dokumentasi bucket penyimpanan dan struktur file |

Kode sumber aplikasi Android disimpan pada [Mobile Repository](https://github.com/Yuratama1/0136_MelodyApp) yang terpisah.

## Rencana Struktur Repository

```text
0136_API_MelodyApp/
├── README.md
├── docs/
│   ├── architecture.md
│   └── api-specification.md
├── database/
│   ├── schema.sql
│   ├── migrations/
│   └── policies/
│       └── rls.sql
├── storage/
│   └── storage-structure.md
└── .gitignore
```

File dan direktori akan ditambahkan secara bertahap sesuai persiapan dan hasil peninjauan task terkait. Struktur yang direncanakan ini tidak berarti bahwa basis data, kebijakan keamanan, atau proyek Supabase sudah dibuat maupun diterapkan.

## Model Data Utama

Rancangan awal basis data yang telah disetujui terdiri dari sembilan tabel:

1. `users`
2. `songs`
3. `artists`
4. `albums`
5. `genres`
6. `playlists`
7. `playlist_songs`
8. `favorites`
9. `play_history`

Detail kolom, batasan data, relasi antartabel, aturan penghapusan, dan hak akses akan didokumentasikan lebih lanjut pada file skema basis data dan kebijakan keamanan.

## Prinsip Keamanan

- Hak akses wajib ditegakkan oleh backend menggunakan RLS, bukan hanya dengan menyembunyikan elemen antarmuka.
- Pendaftaran publik tidak boleh memberikan kemampuan kepada pengguna untuk menetapkan peran Admin bagi dirinya sendiri.
- Pengguna hanya boleh mengakses dan mengelola playlist, favorit, serta riwayat pemutarannya sendiri.
- Hak Admin untuk mengelola katalog musik tidak otomatis memberikan akses ke data musik pribadi pengguna.
- Supabase Service Role Key dan kredensial istimewa lainnya tidak boleh disimpan di dalam aplikasi Android.
- Secret dan file konfigurasi lingkungan lokal tidak boleh diunggah ke repository ini.

## Laporan Progres Mingguan

Laporan ini mencatat progres khusus repository backend/API berdasarkan isi repository dan riwayat commit yang tersedia sampai **17 Desember 2026**. Rancangan atau rencana tidak dianggap sebagai implementasi backend.

### Minggu 1 — 22–28 November 2026
**Fokus: Inisiasi repository dan dokumentasi backend.**

Aktivitas:
- Membuat API Repository pada 24 November 2026.
- Menambahkan README yang menjelaskan tujuan repository dan gambaran backend Melody.
- Menerjemahkan dan melengkapi README ke bahasa Indonesia.
- Mendokumentasikan arah penggunaan Supabase Auth, Supabase REST API (PostgREST), PostgreSQL, Row Level Security (RLS), Supabase Storage, dan MusicBrainz Public API.
- Mencatat rancangan konseptual sembilan entitas data: users, songs, artists, albums, genres, playlists, playlist_songs, favorites, dan play_history.
- Menjelaskan bahwa repository ini merupakan dokumentasi dan aset backend Supabase, bukan server Express.js terpisah.

Hasil:
- Repository API tersedia.
- README awal tersedia dalam bahasa Indonesia.
- Arah arsitektur dan model data konseptual telah didokumentasikan sebagai rancangan.

Batas verifikasi:
- README dan rancangan tidak membuktikan bahwa proyek Supabase, skema PostgreSQL, migrasi, kebijakan RLS, bucket Storage, atau endpoint backend telah dibuat maupun diterapkan.
- Belum ada implementasi backend yang dapat dinyatakan selesai berdasarkan riwayat repository yang diperiksa.

Bukti:
- Riwayat commit API Repository pada 24 November 2026:
  - Initial commit.
  - `docs: define Melody API repository overview`.
  - `docs: terjemahkan README API ke bahasa Indonesia`.

### Minggu 2 — 29 November–5 Desember 2026
**Status:** Tidak ditemukan commit baru pada API Repository dalam periode ini. Belum ada bukti implementasi backend baru yang dapat diverifikasi.

### Minggu 3 — 6–12 Desember 2026
**Status:** Tidak ditemukan commit baru pada API Repository dalam periode ini. Belum ada bukti implementasi backend baru yang dapat diverifikasi.

### Minggu 4 — 13–17 Desember 2026
**Status:** Tidak ditemukan commit baru pada API Repository dalam periode ini. README diperbarui untuk menambahkan rekap progres mingguan; pembaruan dokumentasi ini bukan implementasi backend.

### Ringkasan Status API

| Komponen | Status berdasarkan bukti repository |
|---|---|
| API Repository | Dibuat |
| README backend | Tersedia |
| Arsitektur Supabase | Direncanakan/didokumentasikan |
| Model data sembilan entitas | Rancangan konseptual terdokumentasi |
| Skema PostgreSQL dan migrasi | Belum terverifikasi |
| Kebijakan RLS | Belum terverifikasi |
| Supabase Storage bucket | Belum terverifikasi |
| Endpoint/API backend | Belum terverifikasi |
| Integrasi backend live | Belum terverifikasi |

### Rencana Pencatatan Progres Berikutnya
- Menjalankan task backend sesuai baseline dan persetujuan PM/pemilik proyek.
- Menyimpan skema, migrasi, kebijakan RLS, dan dokumentasi API setelah benar-benar dibuat dan ditinjau.
- Mencatat hasil pengujian dan bukti penerapan secara terpisah dari rancangan.
- Memperbarui laporan mingguan berdasarkan commit dan hasil verifikasi aktual.

---

## Status Pengembangan

**Status saat ini: Repository telah dibuat dan README telah disiapkan. Implementasi backend serta penerapan Supabase belum diverifikasi.**

Aset backend akan ditambahkan secara bertahap mengikuti daftar task Melody yang telah disetujui. Suatu task hanya dinyatakan selesai setelah kriteria penerimaan dan bukti implementasinya ditinjau.

## Repository Terkait

- [Melody Android Mobile Repository](https://github.com/Yuratama1/0136_MelodyApp)

## Teknologi yang Digunakan

- Supabase Auth
- Supabase REST API (PostgREST)
- PostgreSQL
- Row Level Security (RLS)
- Supabase Storage
- MusicBrainz Public API (pencarian metadata musik)

---

README ini menjelaskan arah pengembangan proyek yang telah disetujui. Status pengembangan harus diperbarui berdasarkan perubahan repository dan bukti implementasi yang benar-benar tersedia.
