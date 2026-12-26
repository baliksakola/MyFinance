# Bagan Akun dan Aturan Posting

## Bagan akun

| Jenis | Saldo normal | Contoh |
|---|---|---|
| asset | debit | satu akun per rekening; satu akun per piutang |
| liability | kredit | satu akun per utang |
| equity | kredit | Saldo awal |
| income | kredit | satu akun per kategori pemasukan |
| expense | debit | satu akun per kategori pengeluaran, Beban bunga |

## Aturan posting

| Jenis | Debit | Kredit |
|---|---|---|
| income | rekening | kategori pemasukan |
| expense | kategori pengeluaran | rekening |
| transfer | rekening tujuan | rekening asal |
| openingBalance | rekening | Saldo awal (equity) |
| openingDebt | Saldo awal (equity) | utang |
| debtReceived | rekening | utang |
| debtPrincipalPayment | utang | rekening |
| interestExpense | beban bunga | rekening |
| loanGiven | piutang | rekening |
| loanRepayment | rekening | piutang |
| interestIncome | rekening | pendapatan bunga |

Catatan: mesin ledger hanya memeriksa jenis akun. Membedakan piutang dari
rekening (keduanya asset) menjadi tugas modul utang/piutang.

## Status

`draft → posted | cancelled`, lalu `posted → reversed | replaced`.
