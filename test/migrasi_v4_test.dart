import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';

/// Skema versi 3 (sebelum normalisasi dokumen) dipakai sebagai titik tolak.
const _skemaVersi3 = [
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
  CREATE TABLE satuan_barang (
    id TEXT PRIMARY KEY,
    id_barang TEXT NOT NULL REFERENCES master_barang(id) ON DELETE CASCADE,
    nama_satuan TEXT NOT NULL,
    rasio_ke_dasar REAL NOT NULL,
    harga_jual REAL NOT NULL
  )
  ''',
  '''
  CREATE TABLE nota_penjualan (
    id TEXT PRIMARY KEY,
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
];

void main() {
  sqfliteFfiInit();

  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    for (final ddl in _skemaVersi3) {
      await db.execute(ddl);
    }

    await db.insert('operator_warung', {
      'id': 'op_pemilik',
      'nama_panggilan': 'PEMILIK',
      'aktif_sekarang': 1,
    });

    for (final barang in [
      {'id': 'b1', 'nama': 'Kopi Sachet', 'satuan': 'Pcs', 'hpp': 1200.0},
      {'id': 'b2', 'nama': 'Chiki', 'satuan': 'Bungkus', 'hpp': 800.0},
    ]) {
      await db.insert('master_barang', {
        'id': barang['id'],
        'nama_barang': barang['nama'],
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': barang['satuan'],
        'hpp_terakhir': barang['hpp'],
        'batas_stok_minimum': 5.0,
        'stok_tercatat_dasar': 10.0,
        'aktif': 1,
        'dibuat_pada': '2026-01-01T00:00:00.000',
      });
    }

    // Nota satu baris dan nota dua baris.
    await db.insert('nota_penjualan', {
      'id': 'n1',
      'id_operator': 'op_pemilik',
      'metode_bayar': 'TUNAI',
      'total_tagihan': 6000.0,
      'nominal_kasbon': 0.0,
      'waktu_transaksi': '2026-01-02T08:00:00.000',
    });
    await db.insert('nota_penjualan', {
      'id': 'n2',
      'id_operator': 'op_pemilik',
      'metode_bayar': 'TUNAI',
      'total_tagihan': 5000.0,
      'nominal_kasbon': 0.0,
      'waktu_transaksi': '2026-01-02T09:00:00.000',
    });

    void kejadian({
      required String id,
      required String idBarang,
      required String idOperator,
      required double delta,
      String? referensi,
      double? stokSebelum,
      double? stokSesudah,
    }) {
      db.insert('buku_besar_stok', {
        'id': id,
        'id_barang': idBarang,
        'id_operator': idOperator,
        'nama_operator_saat_itu': 'PEMILIK',
        'jenis_kejadian': 'PENJUALAN_KELUAR',
        'delta_satuan_dasar': delta,
        'stok_sebelum': stokSebelum,
        'stok_sesudah': stokSesudah,
        'hpp_saat_kejadian': 1200.0,
        'id_referensi': referensi,
        'catatan': 'jual',
        'waktu_kejadian': '2026-01-02T08:00:00.000',
      });
    }

    kejadian(id: 'k1', idBarang: 'b1', idOperator: 'op_pemilik', delta: -3, referensi: 'n1');
    kejadian(id: 'k2', idBarang: 'b1', idOperator: 'op_pemilik', delta: -2, referensi: 'n2');
    kejadian(id: 'k3', idBarang: 'b2', idOperator: 'op_pemilik', delta: -4, referensi: 'n2');
    // Referensi menggantung dan operator yang tidak dikenal.
    kejadian(id: 'k4', idBarang: 'b2', idOperator: 'op_hilang', delta: -1, referensi: 'n_tidak_ada');

    await db.execute('PRAGMA foreign_keys = ON;');
  });

  tearDown(() async {
    await db.close();
  });

  test('migrasi v4 menambah kolom jenis dokumen pada kepala nota', () async {
    await PengelolaBasisData.terapkanMigrasiVersi4(db);

    final kolom = await db.rawQuery('PRAGMA table_info(nota_penjualan)');
    final namaKolom = kolom.map((k) => k['name'] as String).toList();
    expect(namaKolom, contains('jenis_nota'));
    expect(namaKolom, contains('id_nota_asal'));

    final nota = await db.query('nota_penjualan', where: 'id = ?', whereArgs: ['n1']);
    expect(nota.first['jenis_nota'], 'PENJUALAN');
  });

  test('migrasi v4 membangun rincian nota dari buku besar', () async {
    await PengelolaBasisData.terapkanMigrasiVersi4(db);

    final rincian = await db.query('nota_detail', orderBy: 'id_nota ASC, urutan ASC');
    expect(rincian.length, 3);

    final n1 = rincian.where((r) => r['id_nota'] == 'n1').toList();
    expect(n1.length, 1);
    // Nota satu baris: harga satuan diturunkan dari total dokumen.
    expect(n1.first['kuantitas'], 3.0);
    expect((n1.first['harga_satuan'] as num).toDouble(), closeTo(2000.0, 0.001));

    final n2 = rincian.where((r) => r['id_nota'] == 'n2').toList();
    expect(n2.length, 2);
    // Nota banyak baris: harga tidak boleh dikarang, dipakai harga pokok.
    expect((n2.first['harga_satuan'] as num).toDouble(), closeTo(1200.0, 0.001));
  });

  test('migrasi v4 menolkan referensi menggantung dan memulihkan operator', () async {
    await PengelolaBasisData.terapkanMigrasiVersi4(db);

    final k4 = await db.query('buku_besar_stok', where: 'id = ?', whereArgs: ['k4']);
    expect(k4.single['id_referensi'], isNull);
    expect(k4.single['id_operator'], 'op_pemilik');

    final k1 = await db.query('buku_besar_stok', where: 'id = ?', whereArgs: ['k1']);
    expect(k1.single['id_referensi'], 'n1');
  });

  test('migrasi v4 tidak menghilangkan satu pun baris buku besar', () async {
    final sebelum = await db.query('buku_besar_stok');
    await PengelolaBasisData.terapkanMigrasiVersi4(db);
    final sesudah = await db.query('buku_besar_stok');
    expect(sesudah.length, sebelum.length);
  });

  test('buku besar memiliki foreign key ke operator dan dokumen', () async {
    await PengelolaBasisData.terapkanMigrasiVersi4(db);

    final fk = await db.rawQuery('PRAGMA foreign_key_list(buku_besar_stok)');
    final tabelInduk = fk.map((f) => f['table'] as String).toSet();
    expect(tabelInduk, contains('operator_warung'));
    expect(tabelInduk, contains('nota_penjualan'));

    final detailFk = await db.rawQuery('PRAGMA foreign_key_list(nota_detail)');
    final indukDetail = detailFk.map((f) => f['table'] as String).toSet();
    expect(indukDetail, contains('nota_penjualan'));
    expect(indukDetail, contains('master_barang'));
  });

  test('menghapus dokumen melepas referensi dan menghapus rinciannya', () async {
    await PengelolaBasisData.terapkanMigrasiVersi4(db);

    await db.delete('nota_penjualan', where: 'id = ?', whereArgs: ['n1']);

    final k1 = await db.query('buku_besar_stok', where: 'id = ?', whereArgs: ['k1']);
    expect(k1.single['id_referensi'], isNull);

    final rincian = await db.query('nota_detail', where: 'id_nota = ?', whereArgs: ['n1']);
    expect(rincian, isEmpty);
  });

  group('skema awal versi 4', () {
    late Database dbBaru;

    setUp(() async {
      dbBaru = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await dbBaru.execute('PRAGMA foreign_keys = ON;');
      await PengelolaBasisData.terapkanSkemaAwal(dbBaru);
      await tanamBarangUji(dbBaru);
    });

    tearDown(() async {
      await dbBaru.close();
    });

    test('tabel dokumen ternormalisasi tersedia', () async {
      final tabel = await dbBaru.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      final nama = tabel.map((t) => t['name'] as String).toSet();
      expect(nama, contains('nota_penjualan'));
      expect(nama, contains('nota_detail'));
      expect(nama, contains('buku_besar_stok'));
    });

    test('dokumen dengan rincian dapat disimpan dan dibaca kembali', () async {
      await dbBaru.insert('nota_penjualan', {
        'id': 'n9',
        'jenis_nota': 'PENJUALAN',
        'id_operator': 'op_pemilik',
        'metode_bayar': 'TUNAI',
        'total_tagihan': 7000.0,
        'nominal_kasbon': 0.0,
        'waktu_transaksi': '2026-02-01T10:00:00.000',
      });
      await dbBaru.insert('nota_detail', {
        'id': 'nd9',
        'id_nota': 'n9',
        'id_barang': idBarangUji,
        'nama_satuan': 'Pcs',
        'kuantitas': 2.0,
        'harga_satuan': 1500.0,
        'subtotal': 3000.0,
        'urutan': 0,
      });

      final rincian = await dbBaru.query('nota_detail', where: 'id_nota = ?', whereArgs: ['n9']);
      expect(rincian.length, 1);
      expect((rincian.first['subtotal'] as num).toDouble(), 3000.0);
    });

    test('tabel panas hanya menyisakan foreign key ke master barang', () async {
      final fk = await dbBaru.rawQuery('PRAGMA foreign_key_list(buku_besar_stok)');
      expect(fk.map((f) => f['table']).toSet(), {'master_barang'});
    });
  });
}
