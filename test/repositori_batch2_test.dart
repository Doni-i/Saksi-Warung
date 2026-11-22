import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_spk.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/koreksi_penjualan.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late ImplementasiRepositoriInventaris repoInventaris;
  late ImplementasiRepositoriSpk repoSpk;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('PRAGMA foreign_keys = ON;');
    await PengelolaBasisData.terapkanSkemaAwal(db);
    await tanamBarangUji(db);

    repoInventaris = ImplementasiRepositoriInventaris.denganPembuka(() async => db);
    repoSpk = ImplementasiRepositoriSpk.denganPembuka(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<ImplementasiRepositoriTransaksi> buatRepoTransaksi() async =>
      ImplementasiRepositoriTransaksi.denganPembuka(() async => db);

  Future<double?> hppKejadianTerakhir(String idBarang) async {
    final rows = await db.query(
      'buku_besar_stok',
      columns: ['hpp_saat_kejadian'],
      where: "id_barang = ? AND jenis_kejadian = 'KULAKAN_MASUK'",
      whereArgs: [idBarang],
      orderBy: 'waktu_kejadian DESC, rowid DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (rows.first['hpp_saat_kejadian'] as num?)?.toDouble();
  }

  test('margin memakai harga satuan eceran, bukan harga per satuan dasar tertinggi', () async {
    // Satuan grosir sengaja dipasang lebih mahal per satuan dasar (2000)
    // daripada satuan eceran (1500), agar MAX() lama memilih angka yang salah.
    await db.insert('satuan_barang', {
      'id': 'sat_kopi_grosir',
      'id_barang': idBarangUji,
      'nama_satuan': 'Grosir',
      'rasio_ke_dasar': 10.0,
      'harga_jual': 20000.0,
    });

    final kandidat = await repoSpk.kumpulkanMetrikKandidat();
    final kopi = kandidat.firstWhere((k) => k.idBarang == idBarangUji);

    // HPP bawaan 1250, harga eceran 1500 -> margin 16,67%.
    expect(kopi.marginPersen, closeTo((1500 - 1250) / 1500 * 100, 0.001));
  });

  test('matriks AHP rusak yang tersimpan tidak dipakai', () async {
    await db.insert(
      'pengaturan_sistem',
      {'kunci': 'matriks_bobot_ahp_v1', 'nilai': '[[1,0],[0,1]]'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final matriks = await repoSpk.muatMatriksPerbandinganAhp();
    expect(matriks, equals(await repoSpk.muatMatriksPerbandinganAhp()));
    expect(matriks.length, 4);
  });

  test('matriks AHP tidak sah ditolak saat disimpan', () async {
    await expectLater(
      repoSpk.simpanMatriksPerbandinganAhp([
        [1.0, 0.0],
        [0.0, 1.0],
      ]),
      throwsArgumentError,
    );
  });

  test('harga pokok mengikuti pembelian terakhir bila total harga tidak diisi', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);

    // Kulakan pertama tanpa total harga: memakai HPP awal barang.
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 10,
    );
    expect(await hppKejadianTerakhir(idBarangUji), 1250.0);

    // Kulakan dengan total harga: HPP dihitung ulang.
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 10,
      totalHargaKulakan: 20000,
    );
    expect(await hppKejadianTerakhir(idBarangUji), 2000.0);

    // Kulakan berikutnya tanpa total harga: memakai HPP kulakan terakhir.
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 5,
    );
    expect(await hppKejadianTerakhir(idBarangUji), 2000.0);
  });

  test('penjualan menulis kepala dokumen, rincian, dan akibat persediaan', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 10,
      totalHargaKulakan: 12500,
    );

    final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
    final hasil = await eksekusi.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitas: 2,
      metodeBayar: 'TUNAI',
    );

    expect(hasil.berhasil, isTrue);
    expect(hasil.idNota, isNotNull);

    final kepala = await db.query('nota_penjualan', where: 'id = ?', whereArgs: [hasil.idNota]);
    expect(kepala.single['jenis_nota'], 'PENJUALAN');
    expect((kepala.single['total_tagihan'] as num).toDouble(), 3000.0);

    final rincian = await db.query('nota_detail', where: 'id_nota = ?', whereArgs: [hasil.idNota]);
    expect(rincian.length, 1);
    expect((rincian.single['kuantitas'] as num).toDouble(), 2.0);
    expect((rincian.single['harga_satuan'] as num).toDouble(), 1500.0);
    expect((rincian.single['subtotal'] as num).toDouble(), 3000.0);

    final kejadian = await db.query(
      'buku_besar_stok',
      where: 'id_referensi = ?',
      whereArgs: [hasil.idNota],
    );
    expect(kejadian.length, 1);
    expect(kejadian.single['jenis_kejadian'], 'PENJUALAN_KELUAR');
    expect((kejadian.single['delta_satuan_dasar'] as num).toDouble(), -2.0);

    final barang = await db.query('master_barang', where: 'id = ?', whereArgs: [idBarangUji]);
    expect((barang.single['stok_tercatat_dasar'] as num).toDouble(), 8.0);
  });

  test('harga yang menyimpang ditandai pada catatan buku besar', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 10,
      totalHargaKulakan: 12500,
    );

    final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
    final hasil = await eksekusi.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitas: 1,
      hargaSatuanOverride: 2000,
      metodeBayar: 'TUNAI',
    );

    final kejadian = await db.query(
      'buku_besar_stok',
      where: 'id_referensi = ?',
      whereArgs: [hasil.idNota],
    );
    expect(kejadian.single['catatan'] as String, contains('HARGA DIUBAH'));
  });

  test('koreksi mengembalikan persediaan lewat dokumen baru', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: 10,
      totalHargaKulakan: 12500,
    );

    final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
    final penjualan = await eksekusi.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitas: 2,
      metodeBayar: 'TUNAI',
    );

    final koreksi = KoreksiPenjualan(repoInventaris, repoTransaksi);
    final hasilKoreksi = await koreksi.jalankan(idNotaAsal: penjualan.idNota!);
    expect(hasilKoreksi.berhasil, isTrue);

    final kepala = await db.query(
      'nota_penjualan',
      where: 'id = ?',
      whereArgs: [hasilKoreksi.idNotaKoreksi],
    );
    expect(kepala.single['jenis_nota'], 'KOREKSI');
    expect(kepala.single['id_nota_asal'], penjualan.idNota);
    expect((kepala.single['total_tagihan'] as num).toDouble(), -3000.0);

    final rincian = await db.query(
      'nota_detail',
      where: 'id_nota = ?',
      whereArgs: [hasilKoreksi.idNotaKoreksi],
    );
    expect((rincian.single['kuantitas'] as num).toDouble(), -2.0);

    final barang = await db.query('master_barang', where: 'id = ?', whereArgs: [idBarangUji]);
    expect((barang.single['stok_tercatat_dasar'] as num).toDouble(), 10.0);

    final kejadianKoreksi = await db.query(
      'buku_besar_stok',
      where: "jenis_kejadian = 'KOREKSI_PENJUALAN'",
    );
    expect(kejadianKoreksi.length, 1);
    expect((kejadianKoreksi.single['delta_satuan_dasar'] as num).toDouble(), 2.0);
  });

  test('penjualan dengan satuan tak terdaftar ditolak dengan pesan, bukan harga nol', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);

    final hasil = await eksekusi.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Karung',
      kuantitas: 1,
      metodeBayar: 'TUNAI',
    );

    expect(hasil.berhasil, isFalse);
    expect(hasil.pesan, contains('tidak terdaftar'));
  });

  test('pencatatan stok masuk menolak satuan tak terdaftar', () async {
    final repoTransaksi = await buatRepoTransaksi();
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);

    final hasil = await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Karung',
      kuantitasMasuk: 1,
    );

    expect(hasil.berhasil, isFalse);
    expect(hasil.pesan, contains('tidak terdaftar'));

    final baris = await db.query('buku_besar_stok', where: 'id_barang = ?', whereArgs: [idBarangUji]);
    expect(baris, isEmpty);
  });
}
