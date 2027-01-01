# T-11E — Backend Technical Decision Register & Consolidation

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Phase:** Backend Technical Decisions  
**Status Dokumen:** PENDING FINAL DOCUMENTATION REVIEW  
**Status Keputusan D-01–D-17:** Telah disetujui sesuai status dan ketentuan masing-masing.  
**Baseline:** SRS Melody v0.1 dan T-11B Backend Database Design

## 1. Tujuan

Dokumen ini mengonsolidasikan 17 keputusan teknis backend Melody yang telah dievaluasi dan disetujui PM bersama Project Owner. Dokumen menjadi acuan keputusan teknis sebelum penyusunan task implementasi backend.

## 2. Prinsip dan Batasan

1. SRS v0.1 tetap terkunci dan tidak diubah.
2. T-11B tetap menjadi baseline desain database.
3. Tidak ada penambahan entitas, kolom, atau fitur tanpa persetujuan.
4. Keputusan teknis tidak otomatis memberikan izin implementasi.
5. Implementasi harus mengikuti keputusan yang telah disetujui.
6. GitHub menjadi source of truth untuk perubahan repository.
7. Implementasi Supabase harus diverifikasi melalui konfigurasi dan bukti deployment yang relevan.

## 3. Decision Register

### D-01 — Duration Unit — APPROVED

- `songs.duration` menggunakan milliseconds.
- Tipe data tetap INTEGER; nilai positif.
- Contoh: 225000 = 3 menit 45 detik.

### D-02 — UUID Generator — APPROVED

- ID tabel menggunakan database-generated UUID.
- `users.id` merupakan pengecualian dan identik dengan `auth.users.id`.
- Fungsi PostgreSQL dan default UUID spesifik belum ditentukan.

### D-03 — Release Year — APPROVED

- `albums.release_year` menggunakan rentang 1900–2100 inklusif.
- NULL diperbolehkan jika tahun tidak diketahui.

### D-04 — Physical Index Strategy — APPROVED

- Menggunakan query-driven index strategy.
- Primary Key dan Unique Constraint tetap dipertahankan.
- Index tambahan berdasarkan kebutuhan query, join, referential action, dan hasil pengukuran.
- Menghindari index duplikat.

### D-05 — Storage Bucket Strategy — APPROVED

Bucket terpisah berdasarkan kategori: Catalog Audio, Album Artwork, dan Artist Images. Nama final bucket belum ditentukan. Playlist cover tetap menggunakan Android Internal Storage.

### D-06 — Maximum File Size — APPROVED

Menggunakan Supabase Free Plan sebagai lingkungan awal. Batas per file:

| File | Batas |
|---|---:|
| MP3 | 20 MB |
| WAV | 50 MB |
| Album Artwork | 5 MB |
| Artist Images | 5 MB |

Audio bucket membutuhkan batas 50 MB; MP3 memerlukan validasi khusus 20 MB. File di atas 6 MB menggunakan resumable upload. Kapasitas total Storage dan bandwidth harus dipantau.

### D-07 — Allowed MIME Types — APPROVED

| Kategori | MIME type |
|---|---|
| Audio | `audio/mpeg` |
| Audio | `audio/wav` |
| Artwork | `image/jpeg`, `image/png`, `image/webp` |
| Artist Image | `image/jpeg`, `image/png`, `image/webp` |

Validasi berdasarkan MIME type, ekstensi, dan isi file. Wildcard MIME tidak digunakan.

### D-08 — Storage Access Strategy — APPROVED

| Bucket | Akses baca | Tulis/update/delete |
|---|---|---|
| Catalog Audio | Private; autentikasi dan Storage RLS | Otorisasi Admin |
| Album Artwork | Public | Otorisasi Admin |
| Artist Images | Public | Otorisasi Admin |

### D-09 — File URL Strategy — APPROVED

- Catalog Audio memakai Signed URL; Album Artwork dan Artist Images memakai Public URL.
- Android menggunakan Supabase Kotlin SDK untuk memperoleh URL.
- Storage Object Path disimpan sebagai referensi objek; Signed URL tidak disimpan permanen.
- Masa berlaku Signed URL dan mekanisme refresh masih TBD.

### D-10 — Supabase Auth Email Configuration — APPROVED

- Custom SMTP digunakan sejak awal.
- Email verification wajib aktif; password reset aktif; email change confirmation aktif; anonymous sign-in nonaktif.
- Email template memakai identitas Melody.
- Penyedia SMTP belum dipilih. Domain verification, SPF, DKIM, DMARC, dan allowed redirect URL harus ditangani.

### D-11 — MusicBrainz Rate Limiting — APPROVED WITH CONDITIONS

- Rate limiting terpusat, minimal 1,1 detik antar-request, request queue terpusat, tanpa request bersamaan yang melanggar batas.
- User-Agent mengidentifikasi Melody dan versinya.
- HTTP 503 ditangani dengan exponential backoff dan jitter.
- Hasil pencarian menggunakan caching.
- Mekanisme implementasi terpusat belum ditentukan. Supabase Edge Function belum disetujui dan memerlukan evaluasi arsitektur tersendiri.

### D-12 — Play History Retention — APPROVED

- Play History disimpan sampai akun dihapus; tidak ada penghapusan otomatis berdasarkan umur.
- Penghapusan akun mengikuti CASCADE.
- Pengguna tidak dapat menghapus riwayat individual melalui aplikasi.
- Pertumbuhan database dipantau.

### D-13 — Play History Recording Threshold — APPROVED

Rumus: **T = min(30.000 ms, 50% × D)**, dengan T threshold dan D durasi lagu dalam milliseconds.

- Waktu pemutaran aktual dihitung; pause dan buffering tidak menambah waktu.
- Seek langsung melewati threshold tidak dianggap pemutaran aktual.
- Satu sesi menghasilkan maksimal satu record.
- Pemutaran ulang pada sesi baru dapat menghasilkan record baru setelah threshold terpenuhi.

### D-14 — Performance Target — APPROVED WITH CLARIFICATIONS

| Komponen | Target |
|---|---:|
| Database query sederhana | P95 ≤ 300 ms |
| API read | P95 ≤ 1.000 ms |
| API write | P95 ≤ 1.500 ms |
| API error rate | < 1% |
| Virtual users | 20 |

Pengujian mencatat dataset, endpoint, konfigurasi, jaringan, durasi, jumlah request, P95, dan error rate. Ini target acceptance, bukan klaim performa aktual.

### D-15 — Accessibility, Language, and Usability — APPROVED

- Bahasa utama Bahasa Indonesia; bahasa tambahan di luar MVP.
- Kontras teks normal minimal 4,5:1; teks besar minimal 3:1.
- Touch target minimal 48 × 48 dp; hormati ukuran font Android.
- Navigasi konsisten; loading, success, empty, dan error feedback tersedia.
- Elemen interaktif memiliki accessibility label.

### D-16 — Display Name Source and Validation — APPROVED

- Pengguna mengisi display name melalui form registrasi Android; nilai dikirim melalui Supabase Auth signup metadata; backend memvalidasi melalui provisioning tepercaya.
- Wajib, minimum 3 karakter, maksimum 50 karakter, trim spasi awal/akhir, tolak kosong setelah trim, mendukung Unicode, dan mengizinkan huruf, angka, spasi, serta tanda baca umum.
- Provisioning gagal terkendali bila data tidak valid. Tidak memakai email sebagai fallback atau placeholder otomatis.
- Tidak ada kolom database baru.

### D-17 — First Admin Provisioning — APPROVED WITH CLARIFICATIONS

- Admin pertama ditetapkan manual oleh pemilik project melalui mekanisme administratif Supabase Dashboard.
- Akun target harus sudah terdaftar dan terverifikasi; `users.id` cocok dengan `auth.users.id`.
- Role diubah menjadi `admin` melalui akses administratif tepercaya.
- Signup publik tetap menghasilkan role `user`; pengguna tidak dapat menaikkan role sendiri.
- Service Role Key tidak masuk APK atau repository publik.

## 4. Hal yang Masih TBD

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

Penyelesaian TBD yang mengubah keputusan yang disetujui memerlukan persetujuan PM dan Project Owner.

## 5. Hubungan dengan T-11B

T-11B tetap baseline desain database. D-01 sampai D-17 melengkapi keputusan teknis yang sebelumnya TBD. T-11B diselaraskan secara dokumentatif pada status keputusan dan daftar unresolved TBD; penyelarasan tidak mengubah struktur sembilan tabel atau requirement SRS.

## 6. Batas Otorisasi

Persetujuan T-11E hanya mencakup keputusan desain teknis. Belum termasuk izin membuat SQL migration, mengubah schema/RLS/Storage/Auth, mengonfigurasi SMTP, membuat Edge Function, mengubah source Android, deployment, commit, atau push. Task implementasi harus disusun dan disetujui terpisah.

## 7. Acceptance Criteria T-11E

Kriteria pemeriksaan dokumen konsolidasi:

- Seluruh 17 keputusan tercatat dengan status dan ketentuan yang telah disetujui.
- TBD yang belum selesai tercatat secara eksplisit.
- Tidak ada konflik atau perubahan terhadap SRS v0.1.
- Hubungan dengan T-11B dan batas otorisasi jelas.
- Pemenuhan kriteria di atas menjadi dasar review PM; kriteria ini tidak dengan sendirinya menetapkan status final dokumen.
- Status dokumen tetap `PENDING FINAL DOCUMENTATION REVIEW` sampai PM menyatakan `ACCEPTED — FINAL DOCUMENTATION`.

## 8. Riwayat Keputusan

| Versi | Keterangan |
|---|---|
| v0.1 | Konsolidasi keputusan D-01 sampai D-17; status dokumen menunggu review dokumentasi final. |
| R1 | Penyelarasan status dokumen, acceptance criteria, dan riwayat versi. Tidak mengubah isi atau status persetujuan D-01–D-17. |
| Berikutnya | Perubahan substantif hanya setelah review dan persetujuan PM/Project Owner. |

**Kesimpulan:** Dokumen ini mengonsolidasikan 17 keputusan teknis dan menjadi bahan review final, bukan izin implementasi backend.


## 9. Catatan Revisi R1

- Revisi R1 hanya memperjelas status dokumen, acceptance criteria, dan riwayat versi.
- Status persetujuan setiap keputusan D-01–D-17 tidak berubah.
- Dua belas TBD tetap terbuka sebagaimana tercatat pada Bagian 4.
- SRS Melody v0.1 dan baseline desain T-11B tidak diubah oleh revisi ini.
- Revisi ini tidak memberikan izin implementasi backend, SQL migration, konfigurasi Supabase, deployment, commit, atau push.
- Status akhir dokumen menunggu review PM.
