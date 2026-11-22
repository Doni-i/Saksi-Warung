import 'package:sqflite/sqflite.dart';

import '../basis_data/pengelola_basis_data.dart';

/// Pemeliharaan catatan pendukung.
///
/// Yang dibersihkan hanya dua log pendukung: perubahan data induk dan aktivitas
/// kunci layar. Buku besar stok **tidak pernah** dipangkas, karena justru
/// catatan itulah yang menjadi bukti.
abstract final class PemeliharaanLog {
  static const String kunciRetensiHari = 'retensi_log_hari';
  static const int retensiBawaanHari = 365;

  static Future<int> bersihkanLogLama({
    int? hariOverride,
    Database? basisData,
  }) async {
    final db = basisData ?? await PengelolaBasisData.instansi.basisData;

    final hari = hariOverride ?? await _hariRetensi(db);
    if (hari <= 0) return 0;

    final batas = DateTime.now()
        .subtract(Duration(days: hari))
        .toIso8601String();

    final terhapusMaster = await db.delete(
      'log_perubahan_master',
      where: 'waktu_kejadian < ?',
      whereArgs: [batas],
    );
    final terhapusKunci = await db.delete(
      'log_audit_kunci',
      where: 'waktu_kejadian < ?',
      whereArgs: [batas],
    );

    return terhapusMaster + terhapusKunci;
  }

  static Future<int> _hariRetensi(Database db) async {
    final rows = await db.query(
      'pengaturan_sistem',
      where: 'kunci = ?',
      whereArgs: [kunciRetensiHari],
    );
    if (rows.isEmpty) return retensiBawaanHari;
    return int.tryParse(rows.first['nilai'] as String) ?? retensiBawaanHari;
  }
}
