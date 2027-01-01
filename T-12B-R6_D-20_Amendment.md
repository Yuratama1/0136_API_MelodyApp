# T-12B-R6 — D-20 Supabase Free Development Workflow Amendment

**Status:** APPROVED BY PROJECT OWNER — DOCUMENTATION AMENDMENT  
**Decision revision:** D-20-R1  
**Scope:** Development workflow documentation only. No database implementation authorization.

## 1. Latar Belakang

D-20 sebelumnya menetapkan Supabase Cloud sebagai environment development pada project development terisolasi, melarang penggunaan production sebagai environment pengujian, dan menyatakan Local Stack bukan target workflow awal. Project Owner kemudian menyetujui workflow awal yang memakai project Cloud `melody-development` pada Supabase Free Plan, tanpa project baru dan tanpa Supabase Branching. Workflow ini menerima bahwa development tidak memiliki isolasi fisik dari production.

Amendment ini merevisi D-20 untuk workflow awal Melody. Ketentuan project development yang terpisah/terisolasi dicatat sebagai ketentuan lama yang direvisi, bukan sebagai karakteristik workflow baru.

## 2. Keputusan Lama D-20

Ketentuan D-20 sebelum amendment:

- Supabase Cloud sebagai environment development.
- Project development harus terisolasi dan tidak menggunakan production sebagai environment test.
- Local Stack bukan target workflow awal.

Ketentuan bahwa development memakai project development yang terisolasi direvisi oleh D-20-R1 di bawah. Perlindungan prosedural untuk perubahan berisiko tetap diperlukan karena tidak ada isolasi fisik.

## 3. D-20-R1 — Supabase Free Development Workflow

Project Owner menyetujui ketentuan berikut:

1. Tetap menggunakan project Supabase `melody-development`.
2. Tetap menggunakan Supabase Free Plan.
3. Tidak membuat project Supabase baru.
4. Tidak menggunakan Supabase Branching.
5. Menggunakan satu project Cloud untuk development.
6. Menerima bahwa environment development tidak memiliki isolasi fisik dari production.

Project development tidak boleh disebut atau dianggap terisolasi secara fisik dari production. D-20-R1 tidak menetapkan bahwa project development dan production adalah project yang sama; keputusan yang tercatat adalah satu project Cloud untuk development, tanpa project baru. Identitas konfigurasi project production dan pemisahan operasionalnya harus diverifikasi sebelum remote operation.

## 4. Pengendalian Risiko Perubahan Remote

Karena workflow tidak memiliki isolasi fisik dari production, terapkan kontrol berikut sebelum dan selama perubahan berisiko:

- Backup diperiksa sebelum migration berisiko.
- Kemampuan restore diverifikasi sebelum perubahan berisiko.
- Setiap SQL migration wajib melalui review sebelum aplikasi.
- Migration dikelola dengan Supabase CLI dan disimpan/versioned melalui Git.
- Setiap perubahan remote memerlukan persetujuan Project Owner.
- Operasi `DROP`, `RESET`, `TRUNCATE`, dan penghapusan data memerlukan persetujuan eksplisit sebelum dijalankan.
- Migration yang sudah diterapkan tidak diedit atau dihapus sembarangan; perubahan berikutnya menggunakan migration baru.
- Forward-fix mengikuti D-26. Backup/restore hanya dilakukan pada environment yang disetujui dan dengan otorisasi eksplisit.
- Jangan menganggap backup tersedia atau restore berhasil tanpa bukti aktual.

## 5. Keputusan Lain yang Dipertahankan

- **D-24:** Supabase CLI tetap digunakan; Docker tidak diwajibkan dan tidak boleh diinstal/dikonfigurasi untuk workflow awal.
- **D-25:** versioned SQL migration dikelola melalui Supabase CLI dan Git, wajib direview; perubahan remote/production memerlukan task dan persetujuan terpisah.
- **D-26:** forward-fix dan backup/restore; migration yang telah diterapkan tidak diedit/dihapus; restore memerlukan persetujuan eksplisit.
- **D-28:** Supabase Dashboard menjadi antarmuka administrasi database; pgAdmin tidak digunakan dalam workflow awal.
- **D-06:** batas Supabase Free Plan tetap: MP3 20 MB, WAV 50 MB, album artwork 5 MB, artist image 5 MB; file di atas 6 MB menggunakan resumable upload; batas storage/bandwidth dipantau.
- D-01–D-19, D-21–D-27 tidak diubah oleh amendment ini, selain perubahan workflow D-20 yang dijelaskan di sini.

## 6. Dampak dan Risiko

- Tidak ada isolasi fisik dari production; salah target project atau operasi destructive berpotensi berdampak pada data remote yang penting.
- Satu project Cloud dipakai untuk development; project baru dan Supabase Branching tidak menjadi kontrol yang tersedia pada workflow awal ini.
- Free Plan dan batas D-06 membatasi kapasitas file/Storage/bandwidth. Pemantauan penggunaan tetap perlu dilakukan.
- Ketersediaan project, identitas target, backup, dan kemampuan restore tidak dibuktikan oleh keputusan ini; masing-masing memerlukan verifikasi sebelum operasi terkait.
- SQL migration, Supabase CLI, review dan Git history menjadi kontrol perubahan, tetapi tidak menggantikan pemeriksaan target project dan backup.

## 7. Hal yang Masih Memerlukan Verifikasi Aktual

1. Project `melody-development` tersedia dan dapat diakses melalui akun berwenang.
2. Target yang dipilih pada Dashboard/CLI benar-benar project development yang dimaksud; tidak salah menargetkan production.
3. Versi PostgreSQL target memenuhi D-19 (16 atau lebih baru).
4. Supabase CLI tersedia dan versinya diketahui.
5. Backup sebelum perubahan berisiko benar-benar tersedia dan kemampuan restore telah diuji/terverifikasi pada environment yang diizinkan.
6. Batas penggunaan Free Plan, Storage, dan bandwidth dipantau.

Amendment tidak menyatakan bahwa verifikasi tersebut sudah dilakukan.

## 8. Batas Otorisasi

Dokumen ini tidak memberi izin untuk membuat/menjalankan SQL atau migration, mengubah schema/RLS/Auth/Storage, menghubungkan atau mengubah project Cloud, melakukan deployment, backup/restore, atau menjalankan operasi destructive. Perubahan remote tetap memerlukan task dan persetujuan Project Owner. `DROP`, `RESET`, `TRUNCATE`, dan penghapusan data memerlukan persetujuan eksplisit.

## 9. Riwayat Revisi

| Revisi | Keterangan |
|---|---|
| D-20 sebelumnya | Supabase Cloud pada project development terisolasi; Local Stack bukan workflow awal. |
| D-20-R1 / T-12B-R6 | Project `melody-development` pada Free Plan, satu project Cloud untuk development, tanpa project baru/Branching; menerima tidak adanya isolasi fisik. Menambahkan kontrol risiko remote. |

T-11B, T-11E, SRS v0.1, D-24, D-25, D-26, D-28, dan D-06 tidak diubah oleh dokumen ini.
