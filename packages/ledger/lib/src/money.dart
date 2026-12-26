/// Nominal disimpan sebagai integer rupiah. Tidak ada floating point.
library;

/// Batas satu nominal: Rp1.000 triliun. Jauh di bawah batas int 64-bit,
/// sehingga penjumlahan ribuan baris tetap aman.
const int maxAmount = 1000000000000000;

class LedgerError implements Exception {
  const LedgerError(this.message);
  final String message;

  @override
  String toString() => 'LedgerError: $message';
}

/// Nominal input selalu positif; arah debit/kredit ditentukan jenis transaksi.
void checkAmount(int amount) {
  if (amount <= 0) throw const LedgerError('Nominal harus lebih dari nol.');
  if (amount > maxAmount) throw const LedgerError('Nominal terlalu besar.');
}

/// Penjumlahan yang menolak overflow.
int checkedAdd(int a, int b) {
  final result = a + b;
  if ((a >= 0) == (b >= 0) && (result >= 0) != (a >= 0)) {
    throw const LedgerError('Perhitungan melebihi batas angka.');
  }
  return result;
}
