import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../inti/keamanan/rantai_buku_besar.dart';

/// Menyimpan baris buku besar bersama tanda tangan rantainya.
///
/// Ujung rantai dibaca dari tabel satu baris, sehingga biaya penambahan baris
/// tetap O(1) berapa pun panjang riwayat yang sudah ada.
abstract final class PenyusunRantaiBukuBesar {
  static Future<void> simpan(
    DatabaseExecutor db,
    Map<String, Object?> baris,
  ) async {
    final ujung = await db.query(
      'rantai_ujung',
      columns: ['urutan', 'hash'],
      where: 'id = 1',
      limit: 1,
    );

    final urutanTerakhir =
        ujung.isEmpty ? 0 : (ujung.first['urutan'] as num).toInt();
    final hashTerakhir =
        ujung.isEmpty ? RantaiBukuBesar.hashAwal : keByte(ujung.first['hash']);

    final urutan = urutanTerakhir + 1;
    final hashSelf = RantaiBukuBesar.hashBaris(
      baris,
      hashSebelum: hashTerakhir,
      urutan: urutan,
    );

    await db.insert('buku_besar_stok', {
      ...baris,
      'urutan_rantai': urutan,
      'hash_sebelum': Uint8List.fromList(hashTerakhir),
      'hash_self': Uint8List.fromList(hashSelf),
    });

    await db.insert('rantai_ujung', {
      'id': 1,
      'urutan': urutan,
      'hash': Uint8List.fromList(hashSelf),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Membaca kolom BLOB dari SQLite. Bergantung platform, nilai dapat
  /// berbentuk Uint8List atau daftar int biasa.
  static List<int> keByte(Object? nilai) {
    if (nilai is Uint8List) return nilai;
    if (nilai is List<int>) return nilai;
    if (nilai is List) return nilai.cast<int>();
    return const <int>[];
  }

  static bool samaIsi(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
