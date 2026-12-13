# jadi-rukun - Paguyuban Jadi Rukun

Aplikasi Flutter web dan Android untuk mengelola anggota serta keuangan
Paguyuban Jadi Rukun.

## Fitur

- Role Super Admin, Admin, dan User dengan akses API yang dibatasi berdasarkan
  role.
- Dashboard ringkasan keuangan dan daftar tunggakan pribadi untuk User.
- Pencatatan pembayaran, alokasi ke tagihan tertua, dan pembagian otomatis
  Rp10.000/Rp10.000/Rp5.000 per periode.
- Pencatatan pengeluaran dari satu atau beberapa pos dana dengan saldo yang
  tidak dapat menjadi negatif.
- Laporan kas masuk, pendapatan iuran, pengeluaran, dan saldo pos.
- Identitas visual memakai logo Paguyuban Jadi Rukun.

## Menjalankan lokal

Pasang Flutter SDK dan Dart SDK. Untuk menjalankan backend lokal, siapkan akun
Super Admin pertama melalui environment variable. Jangan menaruh kata sandi
di file yang akan masuk Git.

Atur environment variable di PowerShell; gunakan kata sandi kuat dan jangan
simpan nilainya ke source control. Setelah server berjalan, biarkan terminal itu
tetap terbuka:

```powershell
$env:JADI_RUKUN_BOOTSTRAP_EMAIL = Read-Host "Email Super Admin"
$env:JADI_RUKUN_BOOTSTRAP_NAME = Read-Host "Nama Super Admin"
$securePassword = Read-Host "Kata sandi minimal 12 karakter" -AsSecureString
$passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
try {
  $env:JADI_RUKUN_BOOTSTRAP_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
} finally {
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
}
Set-Location server
dart pub get
dart run bin/server.dart
```

Jalankan aplikasi Flutter di terminal lain:

```powershell
flutter pub get
flutter run -d chrome
```

Alamat API lokal web adalah `http://localhost:8081`. Android Emulator memakai
`http://10.0.2.2:8081`. Untuk perangkat fisik, arahkan `API_BASE_URL` ke alamat
komputer yang dapat dijangkau perangkat.

Database SQLite lokal dibuat sebagai `server/jadi_rukun.sqlite`. File database,
file environment, dan secrets dikecualikan dari Git. Database baru berisi tiga
pos dana dengan saldo nol; anggota dan akun lain ditambahkan melalui aplikasi.

## Menjalankan API Cloudflare secara lokal

API produksi menggunakan Cloudflare Worker dan D1. Backend Dart/SQLite tetap
tersedia untuk pengembangan lokal, tetapi tidak dipakai di deployment
Cloudflare.

1. Pasang Node.js 22 atau lebih baru dan Wrangler 4.
2. Salin `cloudflare/.dev.vars.example` menjadi `cloudflare/.dev.vars` dan
   masukkan nilai lokal yang kuat untuk bootstrap Super Admin. File tersebut
   sudah dikecualikan dari Git.
3. Ganti ID D1 contoh di `cloudflare/wrangler.toml` dengan ID D1 Cloudflare
   Anda sebelum memakai database remote.
4. Instal dependencies dan jalankan dari folder `cloudflare`:

   ```powershell
   Set-Location cloudflare
   npm ci
   npm run db:local
   npm run dev
   ```

Worker menyediakan endpoint API yang sama dengan aplikasi Flutter. Database
D1 baru tidak memuat anggota, transaksi, atau akun demo.
Untuk smoke test, jalankan Worker di satu terminal dan di terminal lain atur
`BOOTSTRAP_ADMIN_EMAIL`, `BOOTSTRAP_ADMIN_PASSWORD`, serta
`API_BASE_URL=http://127.0.0.1:8787`, lalu jalankan `npm run test:smoke`.

## Deploy ke Cloudflare

Alur GitHub Actions di `.github/workflows/deploy-cloudflare.yml` menjalankan
test/analyzer, membangun Flutter Web, menerapkan migrasi D1, lalu deploy Worker
dan Cloudflare Pages ketika ada push ke branch `main`.

Persiapan satu kali:

1. Instal Wrangler (`npm install --global wrangler@4`) dan autentikasi ke akun
   Cloudflare (`wrangler login`).
2. Buat database `jadi-rukun-db` (`wrangler d1 create jadi-rukun-db`), lalu
   salin ID yang diberikan ke `database_id` di `cloudflare/wrangler.toml`.
3. Buat proyek Cloudflare Pages bernama `jadi-rukun` dan atur `ALLOWED_ORIGINS`
   di `cloudflare/wrangler.toml` ke URL Pages yang
   digunakan.
4. Dari folder `cloudflare`, jalankan migrasi dan deploy Worker pertama kali:

   ```sh
   wrangler d1 migrations apply jadi-rukun-db --remote
   wrangler deploy
   ```

5. Atur tiga Cloudflare Worker secrets:
   `BOOTSTRAP_ADMIN_EMAIL`, `BOOTSTRAP_ADMIN_NAME`, dan
   `BOOTSTRAP_ADMIN_PASSWORD` (minimal 12 karakter). Rahasia hanya disimpan di
   Cloudflare, bukan di repository. Ketika database masih kosong, login pertama
   akan membuat Super Admin tersebut. Hapus ketiga secrets setelah akun awal
   berhasil dibuat.
6. Tambahkan GitHub Actions secrets `CLOUDFLARE_API_TOKEN` dan
   `CLOUDFLARE_ACCOUNT_ID`. Token harus memiliki izin deploy Workers, D1, dan
   Pages untuk akun yang dituju.
7. Tambahkan GitHub Actions variable `API_BASE_URL` dengan URL Worker, misalnya
   `https://jadi-rukun-api.<subdomain-akun>.workers.dev`.
8. Push branch `main`; periksa hasil workflow sebelum membagikan URL aplikasi.

Jangan unggah file `server/jadi_rukun.sqlite`, `.dev.vars`, kredensial, atau
data anggota ke GitHub. Database Cloudflare sengaja dimulai kosong; data perlu
dimasukkan melalui aplikasi setelah akun Super Admin dibuat.

## Validasi lokal

```sh
flutter test
flutter analyze
```

Validasi skema D1 lokal memakai SQLite yang sama dan tidak mengakses Cloudflare:

```powershell
Set-Location server
dart run tool/verify_cloudflare_schema.dart
```

Smoke test Worker lokal (Worker harus sedang berjalan):

```powershell
Set-Location cloudflare
npm run test:smoke
```
