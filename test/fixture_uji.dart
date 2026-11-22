import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Barang uji milik pengujian, tidak bergantung pada katalog contoh aplikasi.
const String idBarangUji = 'brg_uji_kopi';

Future<void> tanamBarangUji(Database db) async {
  await db.insert('master_barang', {
    'id': idBarangUji,
    'kode_sku': null,
    'nama_barang': 'Kopi Uji',
    'kategori': 'Minuman',
    'jenis_barang': 'KEMASAN',
    'satuan_dasar': 'Pcs',
    'hpp_terakhir': 1250.0,
    'batas_stok_minimum': 5.0,
    'stok_tercatat_dasar': 0.0,
    'aktif': 1,
    'dibuat_pada': '2026-01-01T00:00:00.000',
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  await db.insert('satuan_barang', {
    'id': 'sat_uji_pcs',
    'id_barang': idBarangUji,
    'nama_satuan': 'Pcs',
    'rasio_ke_dasar': 1.0,
    'harga_jual': 1500.0,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  await db.insert('satuan_barang', {
    'id': 'sat_uji_rcg',
    'id_barang': idBarangUji,
    'nama_satuan': 'Renceng',
    'rasio_ke_dasar': 10.0,
    'harga_jual': 14000.0,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);
}
