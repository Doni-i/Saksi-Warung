import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_audit.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

const _skemaVersi4 = [
  '''
  CREATE TABLE operator_warung (
    id TEXT PRIMARY KEY,
    nama_panggilan TEXT NOT NULL,
    aktif_sekarang INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE master_barang (
    id TEXT PRIMARY KEY,
    kode_sku TEXT,
    nama_barang TEXT NOT NULL,
    kategori TEXT NOT NULL,
    jenis_barang TEXT NOT NULL,
    satuan_dasar TEXT NOT NULL,
    hpp_terakhir REAL,
    batas_stok_minimum REAL NOT NULL DEFAULT 5.0,
    stok_tercatat_dasar REAL NOT NULL DEFAULT 0.0,
    aktif INTEGER NOT NULL DEFAULT 1,
    dibuat_pada TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE nota_penjualan (
    id TEXT PRIMARY KEY,
    jenis_nota TEXT NOT NULL DEFAULT 'PENJUALAN',
    id_nota_asal TEXT,
    id_operator TEXT NOT NULL,
    metode_bayar TEXT NOT NULL,
    id_pelanggan_kasbon TEXT,
    total_tagihan REAL NOT NULL,
    nominal_kasbon REAL NOT NULL DEFAULT 0.0,
    waktu_transaksi TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE buku_besar_stok (
    id TEXT PRIMARY KEY,
    id_barang TEXT NOT NULL REFERENCES master_barang(id),
    id_operator TEXT NOT NULL,
    nama_operator_saat_itu TEXT,
    jenis_kejadian TEXT NOT NULL,
    delta_satuan_dasar REAL NOT NULL,
    stok_sebelum REAL,
    stok_sesudah REAL,
    hpp_saat_kejadian REAL,
    id_referensi TEXT,
    catatan TEXT,
    waktu_kejadian TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE log_audit_kunci (
    id TEXT PRIMARY KEY,
    id_operator TEXT NOT NULL,
    jenis_aktivitas TEXT NOT NULL,
    keterangan TEXT,
    waktu_kejadian TEXT NOT NULL
  )
  ''',
];

void main() {
  sqfliteFfiInit();

  late Database db;
  late ImplementasiRepositoriInventaris repoInventaris;
  late ImplementasiRepositoriTransaksi repoTransaksi;
  late ImplementasiRepositoriAudit repoAudit;

  Future<void> siapkanSkemaBaru() async {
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
  }

  Future<void> catatKulakan({double jumlah = 5}) async {
    await CatatStokMasuk(repoInventaris, repoTransaksi).jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: jumlah,
      totalHargaKulakan: jumlah * 1250,
    );
  }

  Future<Map<String, Object?>> ujungRantai() async {
    final rows = await db.query('rantai_ujung', where: 'id = 1');
    return rows.single;
  }

  tearDown(() async {
    await db.close();
  });

  group('skema v6', () {
    setUp(siapkanSkemaBaru);

    test('hash rantai disimpan sebagai BLOB 32 byte', () async {
      await catatKulakan();

      final baris = await db.query('buku_besar_stok');
      final hashSelf = baris.single['hash_self'];
      expect(hashSelf, isA<Uint8List>());
      expect((hashSelf as Uint8List).length, 32);

      final kolom = await db.rawQuery('PRAGMA table_info(buku_besar_stok)');
      final tipe = {
        for (final k in kolom) k['name'] as String: k['type'] as String,
      };
      expect(tipe['hash_self'], 'BLOB');
      expect(tipe['hash_sebelum'], 'BLOB');
    });

    test('tabel panas hanya menyisakan foreign key ke master barang', () async {
      final fk = await db.rawQuery('PRAGMA foreign_key_list(buku_besar_stok)');
      expect(fk.map((f) => f['table']).toSet(), {'master_barang'});
    });

    test('ujung rantai mengikuti baris terakhir', () async {
      await catatKulakan();
      await catatKulakan(jumlah: 3);

      final ujung = await ujungRantai();
      final baris = await db.query(
        'buku_besar_stok',
        orderBy: 'urutan_rantai DESC',
        limit: 1,
      );

      expect((ujung['urutan'] as num).toInt(), 2);
      expect(
        (ujung['hash'] as Uint8List),
        equals(baris.single['hash_self'] as Uint8List),
      );
    });

    test('penghapusan baris terakhir terdeteksi lewat ujung rantai', () async {
      await catatKulakan();
      await catatKulakan(jumlah: 3);

      await db.rawDelete('DELETE FROM buku_besar_stok WHERE urutan_rantai = 2');

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isFalse);
      expect(hasil.pesan, contains('ujung rantai'));
    });

    test('penghapusan baris di tengah terdeteksi', () async {
      await catatKulakan();
      await catatKulakan(jumlah: 3);
      await catatKulakan(jumlah: 2);

      await db.rawDelete('DELETE FROM buku_besar_stok WHERE urutan_rantai = 2');

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isFalse);
      expect(hasil.pesan, contains('Rantai terputus'));
    });

    test('rantai utuh setelah beberapa mutasi', () async {
      await catatKulakan(jumlah: 10);
      await EksekusiTransaksiMakro(repoInventaris, repoTransaksi).jalankan(
        idBarang: idBarangUji,
        namaSatuan: 'Pcs',
        kuantitas: 2,
        metodeBayar: 'TUNAI',
      );

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isTrue);
      expect(hasil.jumlahDiperiksa, 2);
    });
  });

  test('migrasi v5 ke v6 mempertahankan baris dan menandatangani ulang', () async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('PRAGMA foreign_keys = ON;');
    for (final ddl in _skemaVersi4) {
      await db.execute(ddl);
    }
    await db.insert('operator_warung', {
      'id': 'op_pemilik',
      'nama_panggilan': 'PEMILIK',
      'aktif_sekarang': 1,
    });
    await db.insert('master_barang', {
      'id': idBarangUji,
      'nama_barang': 'Kopi Uji',
      'kategori': 'Minuman',
      'jenis_barang': 'KEMASAN',
      'satuan_dasar': 'Pcs',
      'batas_stok_minimum': 5.0,
      'stok_tercatat_dasar': 0.0,
      'aktif': 1,
      'dibuat_pada': '2026-01-01T00:00:00.000',
    });
    for (var i = 1; i <= 4; i++) {
      await db.insert('buku_besar_stok', {
        'id': 'k$i',
        'id_barang': idBarangUji,
        'id_operator': 'op_pemilik',
        'nama_operator_saat_itu': 'PEMILIK',
        'jenis_kejadian': 'KULAKAN_MASUK',
        'delta_satuan_dasar': 5.0,
        'stok_sebelum': (i - 1) * 5.0,
        'stok_sesudah': i * 5.0,
        'hpp_saat_kejadian': 1250.0,
        'id_referensi': null,
        'catatan': 'kulakan',
        'waktu_kejadian': '2026-01-0${i}T08:00:00.000',
      });
    }

    final sebelum = (await db.query('buku_besar_stok')).length;

    await PengelolaBasisData.terapkanMigrasiVersi5(db);
    await PengelolaBasisData.terapkanMigrasiVersi6(db);

    expect((await db.query('buku_besar_stok')).length, sebelum);

    final baris = await db.query('buku_besar_stok', orderBy: 'urutan_rantai ASC');
    expect(baris.map((b) => b['urutan_rantai']), [1, 2, 3, 4]);
    expect(baris.first['hash_self'], isA<Uint8List>());

    final ujung = await db.query('rantai_ujung', where: 'id = 1');
    expect((ujung.single['urutan'] as num).toInt(), 4);

    final repo = ImplementasiRepositoriAudit.denganPembuka(() async => db);
    final hasil = await repo.verifikasiRantaiBukuBesar();
    expect(hasil.sah, isTrue);
    expect(hasil.jumlahDiperiksa, 4);
  });
}
