import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

Future<int> _halaman(Database db) async {
  final r = await db.rawQuery('PRAGMA page_count');
  return (r.first.values.first as num).toInt();
}

Future<int> _ukuranHalaman(Database db) async {
  final r = await db.rawQuery('PRAGMA page_size');
  return (r.first.values.first as num).toInt();
}

Future<int> _byte(Database db) async => await _halaman(db) * await _ukuranHalaman(db);

void main() {
  sqfliteFfiInit();

  test('ukuran satu dokumen transaksi', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('PRAGMA foreign_keys = ON;');
    await PengelolaBasisData.terapkanSkemaAwal(db);
    await tanamBarangUji(db);

    final repoInventaris = ImplementasiRepositoriInventaris.denganPembuka(() async => db);
    final repoTransaksi = ImplementasiRepositoriTransaksi.denganPembuka(() async => db);

    // Stok awal cukup besar agar tidak ada penanda anomali yang ikut terukur.
    await CatatStokMasuk(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 5000,
      totalHargaKulakan: 5000 * 1250,
    );

    const jumlah = 500;
    final sebelum = await _byte(db);
    final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
    for (var i = 0; i < jumlah; i++) {
      await eksekusi.jalankan(
        idBarang: idBarangUji,
        namaSatuan: 'Pcs',
        kuantitas: 1,
        metodeBayar: 'TUNAI',
      );
    }
    final sesudah = await _byte(db);

    final perDokumen = (sesudah - sebelum) / jumlah;
    final nota = (await db.query('nota_penjualan')).length;
    final detail = (await db.query('nota_detail')).length;
    final kejadian = (await db.query('buku_besar_stok')).length;

    // ignore: avoid_print
    print('=== UKURAN DOKUMEN ===');
    // ignore: avoid_print
    print('halaman basis data : ${await _halaman(db)} x ${await _ukuranHalaman(db)} B');
    // ignore: avoid_print
    print('total pertumbuhan  : ${sesudah - sebelum} B untuk $jumlah dokumen');
    // ignore: avoid_print
    print('per dokumen        : ${perDokumen.toStringAsFixed(0)} B');
    // ignore: avoid_print
    print('nota/detail/kejadian: $nota / $detail / $kejadian baris');

    expect(perDokumen, greaterThan(0));
    expect(nota, jumlah);
    expect(detail, jumlah);

    await db.close();
  });
}
