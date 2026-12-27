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

## Import

- XLSX (pembaca sendiri) dan CSV, maksimal 5.000 baris.
- Selalu menjadi draft dalam satu batch; batch bisa diposting atau dibatalkan.
- Duplikat: tanggal, jenis, nominal, akun, dan deskripsi sama. Tidak diimpor
  kecuali dicentang.
- Skema database versi 2 (tabel `import_batches`, `import_items`).

## Anggaran

- Harian, mingguan (mulai Senin), bulanan, tahunan, atau rentang khusus.
- Realisasi dari jurnal beban: transfer tidak dihitung, reversal mengoreksi.
- Anggaran tumpang tindih untuk kategori yang sama ditolak. Anggaran
  keseluruhan dihitung terpisah. Peringatan mulai 80%.
- Skema database versi 3 (tabel `budgets`, kolom `transactions.time`).

## Utang dan piutang

- Satu akun ledger per catatan. Sisa dihitung dari jurnal.
- Catatan yang sudah berjalan memakai `openingDebt` (equity → utang).
- Bunga dan biaya diisi manual saat membayar; tidak ada rumus bunga.
- Cicilan pokok bulanan dibagi rata; tanggal 29-31 dipindah ke akhir bulan.
- Sisa tidak boleh minus, termasuk setelah reversal.
- Skema database versi 4 (tabel `debts`, `debt_entries`).

## Pengujian

Setiap aturan perhitungan punya unit test. Test data memakai SQLite di memori.

## Belum diputuskan (PRD bagian 14)

| Area | Yang perlu diputuskan |
|---|---|
| Bunga utang | Perhitungan otomatis (saat ini diisi manual) |
| Alokasi tabungan | Sub-ledger atau akun alokasi |
| Backup | Jadwal latar belakang dan lokasi di luar aplikasi |
| Enkripsi | Pemulihan kunci (saat ini: tidak ada) |
| Lampiran | Lokasi, batas ukuran, backup |
| Health Score | Formula |

## Keamanan

- Database: SQLite3MultipleCiphers. Kunci acak 256-bit di Keystore/Keychain,
  tidak diturunkan dari PIN. Kunci hilang berarti data tidak bisa dipulihkan.
- PIN 6 angka, disimpan sebagai hash PBKDF2. Lupa PIN berarti pasang ulang.
- Setelah 5 kali salah: tunggu 30 detik, berlipat sampai 1 jam.
- Terkunci jika aplikasi ditinggal 30 detik atau lebih.
- Android: `FLAG_SECURE` (tangkapan layar diblokir), backup sistem dimatikan.
- iOS: layar ditutup saat aplikasi tidak aktif.
- Belum diperiksa di perangkat sungguhan. Lampiran belum ada.

## Backup

- File `.ftbk`: JSON seluruh tabel, gzip, AES-256-GCM; kunci dari kata sandi
  (PBKDF2, 200.000 iterasi). Tidak bergantung pada kunci perangkat.
- Pemulihan atomik: skema, relasi, dan keseimbangan jurnal diperiksa dulu.
- Otomatis bersifat best-effort: berjalan saat aplikasi dibuka, bukan di latar
  belakang. 7 salinan terakhir disimpan di folder aplikasi.
- Belum ada: pilihan folder untuk backup otomatis dan notifikasi.

## Transaksi rutin

- Tidak ada posting otomatis; transaksi baru dibuat saat pengguna mengonfirmasi.
- Hanya occurrence yang sudah ditindak yang disimpan; yang menunggu dihitung dari aturan.
- Keputusan untuk PRD bagian 14 (tanggal): tanggal yang tidak ada dipindah ke akhir bulan, akhir pekan tidak digeser, tanggal memakai kalender perangkat.
- Pengingat lokal (FR-R08) dijelaskan di bagian Notifikasi.

## Notifikasi

- Lokal saja. Bawaan mati; izin diminta saat diaktifkan.
- Tanpa nama dan nominal kecuali pengguna mengizinkan (PRD 4.15).
- Jadwal disusun ulang saat data berubah atau aplikasi dibuka (90 hari, paling banyak 40).
- Alarm tidak presisi, sehingga tidak perlu izin alarm presisi.
- Pengaturan disimpan di secure storage, tidak ikut backup.

## Pencarian dan laporan

- Laporan dihitung dari jurnal (sama dengan beranda). Posisi saldo per akhir periode, paling lambat hari ini.
- Rasio pengeluaran tidak ditampilkan jika pemasukan nol. Rasio tabungan dan utang belum ada karena definisinya belum diputuskan.
- Ekspor: XLSX (ringkasan dan transaksi), PDF (ringkasan), CSV transaksi; tidak dienkripsi dan diberi peringatan.
- Belum ada: arsip ZIP lengkap, filter tersimpan, riwayat pencarian, FTS5.
- Target tabungan ditunda atas keputusan pengguna.

## Kategori

- Bisa ditambah, diganti nama, diarsipkan, dan dipulihkan; tidak pernah dihapus.
- Subkategori satu tingkat. Anggaran dan filter induk mencakup anaknya (keputusan pengguna); rincian laporan tetap per kategori.
- Mengarsipkan induk ikut mengarsipkan anaknya.
- Belum ada: ikon, warna, dan kembalikan ke bawaan.

## Beranda

- Widget bisa disembunyikan dan diurutkan; susunannya disimpan di perangkat (tidak ikut backup).
- Arus kas tidak menghitung saldo awal dan transfer antar rekening sendiri.
- Belum ada: insight keuangan, target tabungan, dan rekomendasi widget.

## Panduan awal

- Hanya untuk pengguna tanpa rekening. PIN dibuat oleh layar kunci lebih dulu.
- Belum ada: template profil (isinya belum ditentukan PRD).

## Arsip lengkap

- ZIP berisi `transaksi.csv` dan satu JSON per tabel. Tidak dienkripsi, bukan untuk restore.
- Lampiran belum ada, sehingga belum disertakan.

## Insight keuangan

- Tanggal 1 sampai hari ini dibandingkan dengan rentang yang sama bulan lalu (akhir bulan: bulan lalu penuh).
- Kategori ditandai jika naik minimal 20% (disetujui pengguna). Penanda bisa dimatikan.
- Data belum cukup jika periode pembanding tidak punya pengeluaran. Belum ada prediksi, simulasi, atau skor kesehatan.

## Ikon, warna, dan kategori bawaan (skema 6)

- Kolom `icon` (kunci) dan `color` (indeks palet) pada `categories`; null berarti bawaan.
- "Kembalikan bawaan" mencocokkan nama: memulihkan yang diarsipkan, membuat yang hilang. Bawaan yang sudah diganti namanya dibiarkan.

## Filter tersimpan dan riwayat pencarian

- Disimpan di penyimpanan aman perangkat, tidak ikut backup atau arsip.
- Riwayat menyimpan 5 kata kunci terakhir, dicatat saat tombol cari di keyboard ditekan.

## Pengelolaan rekening

- Nama unik karena import mencocokkan lewat nama.
- Arsip hanya jika saldo nol, tanpa draft, dan tanpa jadwal rutin aktif. Rekening arsip yang bersaldo lagi (misalnya karena pembalikan) tetap ditampilkan.
- Rekening default disimpan di perangkat, tidak ikut backup.

## Template favorit dan duplikasi (skema 7)

- Template hanya mengisi formulir; tidak memposting. Nama sama menimpa. Ikut backup.
- Duplikat selalu draft bertanggal hari ini; hanya pemasukan, pengeluaran, transfer.

## Tagihan

Tagihan adalah aturan rutin berjenis pengeluaran; tidak ada tabel tagihan terpisah. Skema 8 menambah `recurring_rules.end_date` (kosong = tanpa batas) dan frekuensi `once` untuk sekali bayar. Membayar berarti mengonfirmasi satu jadwal: satu transaksi pengeluaran dari rekening yang dipilih. Pembatalan memakai pembalikan transaksi, lalu jadwalnya kembali belum lunas. Aturan hanya bisa dihapus jika belum pernah menjadi transaksi. Nominal berlaku untuk semua jadwal; nominal satu pembayaran bisa diganti saat membayar. Pengingat tagihan muncul sebelum dan pada hari jatuh tempo.

## Tag

Skema 9 menambah `tags` dan `transaction_tags`. Nama tag unik tanpa membedakan huruf besar, paling banyak 10 per transaksi dan 30 huruf per tag. Tag diisi saat mencatat, ikut tersalin saat koreksi dan duplikasi, bisa dicari di Aktivitas, dan ikut dalam backup serta arsip lengkap. Mengubah tag transaksi yang sudah ada belum disediakan. CSV transaksi belum memuat tag.
