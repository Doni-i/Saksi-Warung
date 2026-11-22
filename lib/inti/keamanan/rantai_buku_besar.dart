import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Rantai tanda tangan untuk buku besar stok.
///
/// Setiap baris menandatangani isinya sendiri dan hash baris sebelumnya.
/// Ujung rantai disimpan pada tabel satu baris (`rantai_ujung`), sehingga
/// penambahan baris tidak perlu menelusuri tabel.
abstract final class RantaiBukuBesar {
  /// Awal rantai, dipakai sebagai "hash sebelumnya" untuk baris pertama.
  static List<int> get hashAwal =>
      sha256.convert(utf8.encode('SAKSI_WARUNG_BUKU_BESAR_V1')).bytes;

  /// Bidang yang ikut ditandatangani, dalam urutan tetap.
  static const List<String> bidangTertandatangan = [
    'id',
    'id_barang',
    'id_operator',
    'nama_operator_saat_itu',
    'jenis_kejadian',
    'delta_satuan_dasar',
    'stok_sebelum',
    'stok_sesudah',
    'hpp_saat_kejadian',
    'id_referensi',
    'catatan',
    'waktu_kejadian',
  ];

  static String kanonik(
    Map<String, Object?> baris, {
    required List<int> hashSebelum,
    required int urutan,
  }) {
    final bagian = <String>[base64Encode(hashSebelum), '$urutan'];
    for (final bidang in bidangTertandatangan) {
      bagian.add(_nilai(baris[bidang]));
    }
    return bagian.join('\u001f');
  }

  /// Hash 32 byte untuk satu baris.
  static List<int> hashBaris(
    Map<String, Object?> baris, {
    required List<int> hashSebelum,
    required int urutan,
  }) =>
      sha256
          .convert(
            utf8.encode(kanonik(baris, hashSebelum: hashSebelum, urutan: urutan)),
          )
          .bytes;

  static String _nilai(Object? nilai) {
    if (nilai == null) return '\u0000';
    return nilai.toString();
  }
}
