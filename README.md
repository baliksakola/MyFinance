# FinTrack

Aplikasi keuangan pribadi local-first untuk Android dan iOS (Flutter).

Status: kerangka awal. Sudah ada Beranda, Aktivitas, input transaksi, dan
Rekening. Data **belum dienkripsi**; jangan isi data keuangan asli.

APK uji: tab Actions → workflow "Aplikasi" → artifact `fintrack-apk`. APK
ditandatangani dengan kunci debug yang berganti tiap build, jadi hapus versi
lama sebelum memasang yang baru (datanya ikut terhapus).

- `packages/ledger`: aturan double-entry, Dart murni
- `packages/data`: skema Drift dan penyimpanan ledger
- `app/`: aplikasi Flutter
- `docs/`: arsitektur, ERD, bagan akun dan aturan posting

```sh
cd packages/ledger && dart pub get && dart test
cd ../data && dart pub get && dart run build_runner build && dart test
```
