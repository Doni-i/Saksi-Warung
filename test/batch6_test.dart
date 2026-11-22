import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_audit.dart';
import 'package:saksi_warung/domain/entitas/entri_audit.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/rekonsiliasi_stok_opname.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late ImplementasiRepositoriInventaris repoInventaris;
  late ImplementasiRepositoriTransaksi repoTransaksi;
  late ImplementasiRepositoriAudit repoAudit;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('PRAGMA foreign_keys = ON;');
    await PengelolaBasisData.terapkanSkemaAwal(db);
    await tanamBarangUji(db);

    repoInventaris = ImplementasiRepositoriInventaris.denganPembuka(() async => db);
    repoTransaksi = ImplementasiRepositoriTransaksi.denganPembuka(() async => db);
    repoAudit = ImplementasiRepositoriAudit.denganPembuka(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> kulakan(double jumlah) async {
    await CatatStokMasuk(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: jumlah,
      totalHargaKulakan: jumlah * 1250,
    );
  }

  test('opname mencatat selisih fisik terhadap catatan', () async {
    await kulakan(10);

    final hasil = await RekonsiliasiStokOpname(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      jumlahFisikTerhitungDasar: 7,
    );

    expect(hasil.berhasil, isTrue);
    expect(hasil.selisihDasar, -3);

    final kejadian = await db.query(
      'buku_besar_stok',
      where: "id_barang = ? AND jenis_kejadian = 'SELISIH_OPNAME'",
      whereArgs: [idBarangUji],
    );
    expect(kejadian.length, 1);
    expect((kejadian.single['delta_satuan_dasar'] as num).toDouble(), -3);

    final barang = await db.query('master_barang', where: 'id = ?', whereArgs: [idBarangUji]);
    expect((barang.single['stok_tercatat_dasar'] as num).toDouble(), 7);
  });

  test('opname tanpa selisih tidak menulis kejadian', () async {
    await kulakan(10);

    final hasil = await RekonsiliasiStokOpname(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      jumlahFisikTerhitungDasar: 10,
    );

    expect(hasil.selisihDasar, 0);
    final kejadian = await db.query(
      'buku_besar_stok',
      where: "jenis_kejadian = 'SELISIH_OPNAME'",
    );
    expect(kejadian, isEmpty);
  });

  test('penjualan melebihi stok tetap dicatat dan ditandai anomali', () async {
    await kulakan(1);

    final hasil = await EksekusiTransaksiMakro(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitas: 2,
      metodeBayar: 'TUNAI',
    );

    expect(hasil.berhasil, isTrue);
    expect(hasil.memicuAnomaliStokMinus, isTrue);

    final barang = await db.query('master_barang', where: 'id = ?', whereArgs: [idBarangUji]);
    expect((barang.single['stok_tercatat_dasar'] as num).toDouble(), -1);

    final anomali = await db.query(
      'buku_besar_stok',
      where: "jenis_kejadian = 'ANOMALI_STOK_MINUS'",
    );
    expect(anomali.length, 1);
    // Penanda anomali tidak mengubah saldo; perubahan fisik ada pada penjualan.
    expect((anomali.single['delta_satuan_dasar'] as num).toDouble(), 0);

    final penjualan = await db.query(
      'buku_besar_stok',
      where: "jenis_kejadian = 'PENJUALAN_KELUAR'",
    );
    expect((penjualan.single['delta_satuan_dasar'] as num).toDouble(), -2);
  });

  test('anomali masuk kategori yang butuh perhatian pada jejak audit', () async {
    await kulakan(1);
    await EksekusiTransaksiMakro(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitas: 2,
      metodeBayar: 'TUNAI',
    );

    final anomali = await repoAudit.ambilTimelineAudit(
      kategori: KategoriAudit.anomaliDanOpname,
    );

    expect(anomali, isNotEmpty);
    expect(anomali.every((e) => e.butuhPerhatian), isTrue);
  });
}
