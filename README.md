# FinTrack

Aplikasi keuangan pribadi local-first untuk Android dan iOS (Flutter).

Status: kerangka awal. Sudah ada Beranda, Aktivitas, input transaksi, dan
Rekening. Database terenkripsi dan dikunci PIN,
dengan backup terenkripsi.

APK uji: tab Actions → workflow "Aplikasi" → artifact `fintrack-apk`. APK
ditandatangani dengan kunci debug yang berganti tiap build, jadi hapus versi
lama sebelum memasang yang baru (datanya ikut terhapus).

iOS: artifact `fintrack-ipa` belum ditandatangani. Pasang lewat AltStore atau
Sideloadly (Apple ID gratis, berlaku 7 hari), atau tanda tangani dengan akun
Apple Developer untuk TestFlight.

- `packages/ledger`: aturan double-entry, Dart murni
- `packages/data`: skema Drift dan penyimpanan ledger
- `app/`: aplikasi Flutter
- `docs/`: arsitektur, ERD, bagan akun dan aturan posting

```sh
cd packages/ledger && dart pub get && dart test
cd ../data && dart pub get && dart run build_runner build && dart test
```
