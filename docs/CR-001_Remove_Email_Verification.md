# CR-001 — Penghapusan Verifikasi Email pada Registrasi Melody

- **Status:** Proposed — menunggu review dan persetujuan melalui PR
- **Tanggal:** 30 Desember 2026
- **Pemilik keputusan:** User / Project Owner
- **Dokumen terdampak:** SRS Melody v0.2 (Draft), FR autentikasi, keputusan teknis D-10, spesifikasi Supabase Auth
- **Baseline historis:** SRS v0.1 tetap dipertahankan tanpa perubahan sebagai arsip

## 1. Latar Belakang

Project Owner memutuskan bahwa Melody tidak akan membeli atau menggunakan domain khusus untuk kebutuhan email verifikasi. Alur registrasi harus lebih sederhana: pengguna mengisi Display Name, Email, Password, dan Confirm Password, kemudian dapat langsung masuk tanpa membuka email konfirmasi.

SRS v0.1 dan draft SRS v0.2 yang tersedia masih memuat persyaratan verifikasi email. Karena itu, perubahan ini harus dicatat sebagai perubahan requirement dan tidak boleh dianggap sebagai isi SRS lama.

## 2. Keputusan Perubahan yang Diminta

1. Registrasi tetap menggunakan Supabase Auth dan field Display Name, Email, Password, serta Confirm Password.
2. Sistem tidak mengirim email konfirmasi/verifikasi setelah registrasi.
3. Akun yang berhasil dibuat dapat langsung melakukan login tanpa menunggu atau menyelesaikan verifikasi email.
4. Akses ke fitur utama tidak bergantung pada status verifikasi email.
5. Registrasi publik tetap menetapkan role awal sebagai User; pengguna tidak dapat memilih atau menetapkan role Admin.
6. Login, pemulihan sesi, refresh token, dan logout tetap mengikuti requirement autentikasi yang lain.
7. Forgot Password / Reset Password tetap dipertahankan sebagai kebutuhan terpisah. Alur ini masih memerlukan email pemulihan dan layanan pengiriman email yang tersedia.

## 3. Requirement yang Terdampak

| Requirement / bagian | Baseline sebelumnya | Perubahan yang diusulkan |
|---|---|---|
| FR-007 | Mengirim verifikasi email setelah registrasi dan memberi status verifikasi | Hapus kewajiban verifikasi email setelah registrasi |
| FR-008 | Membatasi fitur utama sampai email terverifikasi | Hapus pembatasan akses yang bergantung pada status verifikasi |
| Deskripsi 3.1 | Fitur utama hanya untuk akun terverifikasi | Akses diberikan setelah autentikasi berhasil, sesuai role dan kebijakan keamanan |
| Alur registrasi | Registrasi → email verifikasi → verifikasi → login | Registrasi berhasil → login dapat dilakukan langsung |
| UC-02 | Use case verifikasi email | Hapus UC-02; nomor use case berikutnya perlu ditinjau konsistensinya |
| Sequence / Activity / diagram | Memuat langkah verifikasi email | Perbarui agar mencerminkan alur tanpa verifikasi |
| Asumsi dan ketergantungan | Verifikasi email bergantung pada konfigurasi Auth dan email delivery | Hapus ketergantungan verifikasi; pertahankan ketergantungan email untuk reset password |

Nomor FR-007 dan FR-008 di atas perlu ditangani secara konsisten pada dokumen revisi: jangan membiarkan ID requirement yang dihapus tetap dirujuk sebagai requirement aktif. Penomoran ulang atau penandaan “withdrawn” harus diputuskan saat konsolidasi SRS v0.2.

## 4. Dampak pada Keputusan Teknis D-10

D-10 sebelumnya mewajibkan custom SMTP sejak awal, email confirmation, password reset, dan email-change confirmation.

Usulan revisi:
- Hapus kewajiban email confirmation untuk registrasi.
- Hapus kewajiban custom SMTP sejak awal sebagai prasyarat registrasi/login.
- Gunakan Supabase built-in SMTP untuk kebutuhan email yang masih dipertahankan, khususnya Forgot Password / Reset Password, selama batasan layanan bawaan diterima.
- Jangan menganggap email reset password sudah siap untuk penggunaan publik berskala umum. Batasan dan rate limit layanan bawaan harus diuji serta didokumentasikan.
- Kebijakan konfirmasi perubahan alamat email perlu ditinjau terpisah sebelum diubah; CR ini tidak otomatis menonaktifkannya.

## 5. Dampak Teknis dan Keamanan

- Konfigurasi Supabase Auth yang dituju untuk implementasi: Confirm email dinonaktifkan.
- Engineer tidak boleh mengubah konfigurasi Auth project cloud sebelum task implementasi disetujui dan ada pemeriksaan kesiapan.
- Hak akses Admin tetap ditentukan oleh mekanisme role tepercaya di backend; tidak boleh didasarkan pada input pengguna atau user-editable metadata.
- Penghapusan verifikasi email mengurangi pemeriksaan kepemilikan alamat email. Risiko salah ketik, alamat email yang tidak dimiliki pendaftar, dan penyalahgunaan akun perlu dicatat.
- Kebijakan password, session, JWT, RLS, dan kontrol role tidak berubah karena CR ini.
- Email untuk reset password tetap membutuhkan mekanisme pengiriman email yang berfungsi.

## 6. Di Luar Scope

CR ini tidak mengubah:
- Field registrasi Display Name, Email, Password, dan Confirm Password.
- Minimum password dan validasi formulir lain.
- Login email/password melalui Supabase Auth.
- JWT access token, refresh token, persistensi sesi, dan logout.
- Forgot Password / Reset Password.
- Role awal User dan proses penetapan Admin secara manual.
- SRS v0.1 sebagai arsip historis.

## 7. Rencana Pembaruan Dokumen

Setelah CR disetujui:
1. Revisi SRS v0.2 menjadi versi revisi yang mencerminkan alur tanpa verifikasi email; jangan mengubah atau menimpa SRS v0.1.
2. Perbarui FR, use case, sequence diagram, activity diagram, asumsi/ketergantungan, dan kriteria penerimaan yang terdampak.
3. Revisi D-10 dan decision register dengan catatan bahwa custom SMTP tidak menjadi prasyarat registrasi/login, sementara email reset password tetap diperlukan.
4. Buat task implementasi terpisah untuk mobile dan Supabase Auth.
5. Verifikasi konfigurasi Auth dan alur registrasi/login/reset password sebelum menyatakan implementasi selesai.

## 8. Acceptance Criteria Perubahan Requirement

- [ ] Registrasi berhasil tanpa mengirim email verifikasi.
- [ ] Pengguna dapat login segera setelah registrasi berhasil.
- [ ] Akses fitur utama tidak diblokir oleh status email belum terverifikasi.
- [ ] Registrasi publik tetap menghasilkan role User.
- [ ] Forgot Password / Reset Password tetap tercakup dan alur email pemulihannya diuji.
- [ ] Semua referensi verifikasi email pada SRS revisi, use case, dan diagram telah dihapus atau diperbarui.
- [ ] SRS v0.1 tetap tidak berubah dan disimpan sebagai arsip.
- [ ] D-10 dan dokumentasi teknis telah diperbarui secara konsisten.

## 9. Catatan Status

Dokumen ini merekam keputusan arah perubahan dari Project Owner, tetapi perubahan requirement belum dianggap terintegrasi ke SRS sampai PR ini direview dan diterima. PR ini hanya mengubah dokumentasi; tidak mengubah Supabase Auth, database, Storage, aplikasi mobile, atau konfigurasi cloud.
