# FinTrack

Aplikasi keuangan pribadi local-first untuk Android dan iOS (Flutter).

Status: fondasi (Phase 0 dan mesin ledger). Belum ada tampilan.

- `packages/ledger`: aturan double-entry, Dart murni
- `packages/data`: skema Drift dan penyimpanan ledger
- `docs/`: arsitektur, ERD, bagan akun dan aturan posting

```sh
cd packages/ledger && dart pub get && dart test
cd ../data && dart pub get && dart run build_runner build && dart test
```
