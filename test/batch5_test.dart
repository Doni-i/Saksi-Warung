import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/csv/parsing_barang_csv.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_retur_barang.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/rekonsiliasi_stok_opname.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:saksi_warung/presentasi/pengendali/pengendali_inventaris.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

void main() {
  sqfliteFfiInit();

  group('pembaca CSV barang', () {
    test('membaca baris lengkap', () {
      final hasil = ParsingBarangCsv.urai(
        'Chiki ; Makanan Ringan ; KEMASAN ; Bungkus ; 3500 ; 2600 ; 15 ; Renceng ; 10 ; 32000',
      );
      expect(hasil.galat, isEmpty);
      final baris = hasil.baris.single;
      expect(baris.nama, 'Chiki');
      expect(baris.jenisBarang, 'KEMASAN');
      expect(baris.satuanDasar, 'Bungkus');
      expect(baris.hargaJual, 3500);
      expect(baris.hpp, 2600);
      expect(baris.batasMinimum, 15);
      expect(baris.satuanGrosir, 'Renceng');
      expect(baris.rasioGrosir, 10);
      expect(baris.hargaGrosir, 32000);
    });

    test('kolom kosong dilewati dan komentar diabaikan', () {
      final hasil = ParsingBarangCsv.urai('''
# contoh
Es Teh ; Minuman ; KEMASAN ; Bungkus ; 3000 ; ; 15

''');
      expect(hasil.galat, isEmpty);
      expect(hasil.baris.single.hpp, isNull);
      expect(hasil.baris.single.batasMinimum, 15);
    });

    test('koma diterima sebagai pemisah desimal', () {
      final hasil = ParsingBarangCsv.urai('Gula ; Bahan ; CURAH ; Gram ; 0 ; 15,5 ; 2000');
      expect(hasil.galat, isEmpty);
      expect(hasil.baris.single.hpp, 15.5);
      expect(hasil.baris.single.jenisBarang, 'CURAH');
    });

    test('kolom kurang dilaporkan dengan nomor baris', () {
      final hasil = ParsingBarangCsv.urai('Es Teh ; Minuman ; KEMASAN');
      expect(hasil.adaGalat, isTrue);
      expect(hasil.galat.first, contains('Baris 1'));
      expect(hasil.baris, isEmpty);
    });

    test('batas minimum nol ditolak', () {
      final hasil = ParsingBarangCsv.urai('Es Teh ; Minuman ; KEMASAN ; Bungkus ; 3000 ; 800 ; 0');
      expect(hasil.adaGalat, isTrue);
      expect(hasil.galat.first, contains('batas stok minimum'));
    });

    test('satuan grosir tanpa isi ditolak', () {
      final hasil = ParsingBarangCsv.urai(
        'Es Teh ; Minuman ; KEMASAN ; Bungkus ; 3000 ; 800 ; 15 ; Renceng ; ; 32000',
      );
      expect(hasil.adaGalat, isTrue);
      expect(hasil.galat.first, contains('isi per satuan grosir'));
    });
  });

  group('arus persediaan dan impor CSV', () {
    late Database db;
    late ImplementasiRepositoriInventaris repoInventaris;
    late ImplementasiRepositoriTransaksi repoTransaksi;
    late PengendaliInventaris pengendali;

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
      pengendali = PengendaliInventaris(
        repoInventaris,
        CatatStokMasuk(repoInventaris, repoTransaksi),
        RekonsiliasiStokOpname(repoInventaris, repoTransaksi),
        CatatReturBarang(repoInventaris, repoTransaksi),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('mutasi masuk dan keluar terhitung per barang', () async {
      final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);
      await catatMasuk.jalankan(
        idBarang: idBarangUji,
        namaSatuan: 'Pcs',
        kuantitasMasuk: 10,
        totalHargaKulakan: 12500,
      );
      final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
      await eksekusi.jalankan(
        idBarang: idBarangUji,
        namaSatuan: 'Pcs',
        kuantitas: 3,
        metodeBayar: 'TUNAI',
      );

      await pengendali.muatArus(7);
      final arus = pengendali.arusPersediaan.firstWhere((a) => a.idBarang == idBarangUji);

      expect(arus.masuk, 10);
      expect(arus.keluar, 3);
      expect(arus.bersih, 7);
      expect(arus.adaMutasi, isTrue);
    });

    test('rentang arus dapat diubah', () async {
      await pengendali.muatArus(30);
      expect(pengendali.rentangArusHari, 30);
    });

    test('impor CSV menambah barang dan melaporkan baris bermasalah', () async {
      final hasil = await pengendali.imporBarangCsv('''
Barang Impor A ; Minuman ; KEMASAN ; Bungkus ; 2500 ; 1100 ; 25 ; Pak ; 10 ; 23000
Barang Impor B ; Makanan Ringan ; KEMASAN ; Bungkus ; 3500 ; 2600 ; 15
Barang Impor C ; Bahan ; KEMASAN ; Batang ; 0 ; 15 ; 200
Baris Rusak ; Minuman ; KEMASAN
''');

      expect(hasil.berhasil, isTrue);
      expect(hasil.pesan, contains('3 barang ditambahkan'));

      final baris = await db.query('master_barang', where: 'nama_barang = ?', whereArgs: ['Barang Impor A']);
      expect(baris.length, 1);

      final satuan = await db.query(
        'satuan_barang',
        where: 'id_barang = ?',
        whereArgs: [baris.single['id']],
      );
      expect(satuan.length, 2);
      expect(satuan.map((s) => s['nama_satuan']).toSet(), {'Bungkus', 'Pak'});
    });

    test('impor CSV tanpa baris sah tidak mengubah data', () async {
      final sebelum = (await db.query('master_barang')).length;

      final hasil = await pengendali.imporBarangCsv('hanya satu kolom');
      expect(hasil.berhasil, isFalse);

      final sesudah = (await db.query('master_barang')).length;
      expect(sesudah, sebelum);
    });
  });
}
