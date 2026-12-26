# Arsitektur Teknis

## Lapisan

| Lapisan | Isi | Status |
|---|---|---|
| `packages/ledger` | Aturan akuntansi, Dart murni | Ada |
| `packages/data` | Drift, repository | Ada (inti) |
| `app/` | Flutter, Riverpod, GoRouter, ARB | Kerangka awal |

Ketergantungan hanya ke bawah: app → data → ledger. UI tidak menulis tabel
langsung; semua penulisan ledger lewat `LedgerRepository`.

## Keputusan

- Nominal: integer rupiah, maksimum 10^15 per baris.
- Saldo dihitung dari jurnal, tanpa cache.
- Jurnal tidak bisa diubah atau dihapus (trigger database).
- Posting, reversal, dan replace berjalan dalam satu transaksi SQLite.
- Jurnal reversal memakai tanggal jurnal asal, sehingga laporan dan anggaran
  periode itu terkoreksi. Waktu koreksi tercatat di `created_at` (UTC).
- Tanggal keuangan disimpan `YYYY-MM-DD`.
- Saldo rekening boleh negatif (PRD tidak melarang).
- Test ledger dan data dijalankan di GitHub Actions.

## Pengujian

Setiap aturan perhitungan punya unit test. Test data memakai SQLite di memori.

## Belum diputuskan (PRD bagian 14)

| Area | Yang perlu diputuskan |
|---|---|
| Bunga utang | Metode, biaya, alokasi pokok/bunga |
| Alokasi tabungan | Sub-ledger atau akun alokasi |
| Anggaran | Periode, zona waktu, tumpang tindih |
| Rutin | Tanggal 29–31, akhir pekan, zona waktu |
| Backup | Jadwal dan lokasi di Android/iOS |
| Enkripsi | Pemulihan kunci (saat ini: tidak ada) |
| Lampiran | Lokasi, batas ukuran, backup |
| Import | Definisi duplikat |
| Health Score | Formula |

## Keamanan

- Database: SQLite3MultipleCiphers. Kunci acak 256-bit di Keystore/Keychain,
  tidak diturunkan dari PIN. Kunci hilang berarti data tidak bisa dipulihkan.
- PIN 6 angka, disimpan sebagai hash PBKDF2. Lupa PIN berarti pasang ulang.
- Setelah 5 kali salah: tunggu 30 detik, berlipat sampai 1 jam.
- Terkunci jika aplikasi ditinggal 30 detik atau lebih.
- Android: `FLAG_SECURE` (tangkapan layar diblokir), backup sistem dimatikan.
- iOS: layar ditutup saat aplikasi tidak aktif.
- Belum diperiksa di perangkat sungguhan. Lampiran dan backup belum ada.
