# T-12B-R4 — Development Environment Workflow Decision Update

**Status:** DRAFT FOR PM REVIEW  
**Scope:** Dokumentasi keputusan workflow saja. Tidak memberi izin implementasi.

## 1. Tujuan dan Baseline

Revisi ini mencatat keputusan Project Owner terbaru tentang workflow backend Melody. SRS v0.1 tetap terkunci. T-11B tetap baseline desain database. Keputusan ini tidak mengubah schema, Auth, RLS, Storage, maupun baseline T-11B/T-11E.

## 2. Keputusan Workflow

### D-20 — Backend Test/Development Environment (Revisi)

- Supabase Cloud menjadi lingkungan development.
- Harus menggunakan project development terisolasi.
- Project production tidak boleh diperlakukan sebagai lingkungan pengujian.
- Supabase Local Stack tidak lagi menjadi target workflow awal.
- Perubahan remote/production tetap membutuhkan task dan otorisasi terpisah sesuai D-25.

### D-24 — Development Tooling (Revisi)

- Supabase CLI tetap digunakan untuk pengelolaan migration berversi.
- Docker-compatible runtime tidak diperlukan dalam workflow awal.
- Docker tidak boleh diinstal atau dikonfigurasi untuk workflow ini.

### D-25 — Migration Management (Dipertahankan)

- Migration memakai Supabase CLI.
- Migration versioned disimpan dan dilacak di Git.
- Migration harus direview sebelum diterapkan.
- Perubahan remote/production membutuhkan task dan persetujuan terpisah.
- Migration yang telah diterapkan tidak diedit kasual; perubahan berikutnya dibuat sebagai migration baru.

### D-26 — Rollback (Dipertahankan)

- Strategi rollback adalah forward-fix dan backup/restore.
- Migration yang telah diterapkan tidak diedit atau dihapus.
- Kemampuan backup/restore diperiksa sebelum perubahan berisiko.
- Restore hanya di environment yang disetujui dan dengan otorisasi eksplisit.
- Tidak ada remote/production reset atau restore yang diotorisasi oleh revisi ini.

### D-28 — Database Administration Interface (Baru)

- pgAdmin tidak digunakan dalam workflow awal Melody.
- Supabase Dashboard menjadi antarmuka administrasi database.
- Keputusan ini tidak memberi izin mengubah database atau konfigurasi Supabase.

## 3. Hubungan dengan Keputusan dan Dokumen Sebelumnya

1. Revisi D-20 menggantikan rekomendasi Supabase Local Stack sebagai workflow awal yang tercatat pada laporan T-12B-R1 di percakapan.
2. Revisi D-24 menggantikan kebutuhan Docker-compatible runtime dalam workflow awal yang tercatat pada laporan T-12B-R1/R2/R3 di percakapan.
3. D-25 dan D-26 tetap tidak berubah.
4. D-28 mencatat keputusan baru bahwa pgAdmin tidak digunakan.
5. D-18, D-19, D-21–D-23, D-27, dan D-01–D-17 tidak diubah oleh revisi workflow ini.
6. T-11B dan T-11E tetap baseline sebelumnya dan tidak diedit. Pemeriksaan repository menemukan kedua file di workspace; keduanya masih untracked.
7. Tidak ditemukan file T-12B-R1/R2/R3 pada repository atau path unduhan yang diperiksa. R1–R3 sebelumnya disampaikan sebagai laporan di percakapan; tidak ada file historis yang dihapus atau ditimpa.

## 4. Kondisi yang Belum Diverifikasi

- Keberadaan project Supabase Cloud development yang terisolasi belum diverifikasi.
- Identitas/pemisahan dari project production belum diverifikasi.
- Supabase CLI belum ditemukan pada pemeriksaan host sebelumnya; status install terkini perlu diperiksa ulang sebelum penggunaan.
- Tidak ada koneksi ke project Supabase yang dilakukan dalam revisi ini.
- Status backup/restore, role akses Dashboard, dan kesiapan migration workflow belum diuji.

Keputusan workflow tidak merupakan bukti bahwa environment tersebut sudah tersedia atau aman digunakan.

## 5. Batas Otorisasi

Revisi ini hanya pembaruan dokumentasi keputusan. Tidak ada izin untuk menginstal Supabase CLI, menghubungkan atau mengubah project Cloud, menjalankan SQL/migration, mengubah database/konfigurasi, melakukan deployment, backup/restore, commit, push, merge, atau membuat PR.

## 6. Riwayat Revisi

| Versi | Keterangan |
|---|---|
| R4 | Mencatat D-20 dan D-24 yang direvisi, mempertahankan D-25/D-26, menambah D-28, dan membedakan keputusan dari verifikasi environment aktual. |
