import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_audit.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Skema versi 3 secukupnya, untuk menguji jalur naik-versi pada berkas nyata.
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
    id TEXT PRIMARY KEY, kode_sku TEXT, nama_barang TEXT NOT NULL,
    kategori TEXT NOT NULL, jenis_barang TEXT NOT NULL, satuan_dasar TEXT NOT NULL,
    hpp_terakhir REAL, batas_stok_minimum REAL NOT NULL DEFAULT 5.0,
    stok_tercatat_dasar REAL NOT NULL DEFAULT 0.0,
    aktif INTEGER NOT NULL DEFAULT 1, dibuat_pada TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE satuan_barang (
    id TEXT PRIMARY KEY,
    id_barang TEXT NOT NULL REFERENCES master_barang(id) ON DELETE CASCADE,
    nama_satuan TEXT NOT NULL, rasio_ke_dasar REAL NOT NULL, harga_jual REAL NOT NULL
  )
  ''',
  '''
  CREATE TABLE nota_penjualan (
    id TEXT PRIMARY KEY, id_operator TEXT NOT NULL, metode_bayar TEXT NOT NULL,
    id_pelanggan_kasbon TEXT, total_tagihan REAL NOT NULL,
    nominal_kasbon REAL NOT NULL DEFAULT 0.0, waktu_transaksi TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE buku_besar_stok (
    id TEXT PRIMARY KEY,
    id_barang TEXT NOT NULL REFERENCES master_barang(id),
    id_operator TEXT NOT NULL, nama_operator_saat_itu TEXT,
    jenis_kejadian TEXT NOT NULL, delta_satuan_dasar REAL NOT NULL,
    stok_sebelum REAL, stok_sesudah REAL, hpp_saat_kejadian REAL,
    id_referensi TEXT, catatan TEXT, waktu_kejadian TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE log_audit_kunci (
    id TEXT PRIMARY KEY, id_operator TEXT NOT NULL,
    jenis_aktivitas TEXT NOT NULL, keterangan TEXT, waktu_kejadian TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE pengaturan_sistem (kunci TEXT PRIMARY KEY, nilai TEXT NOT NULL)
  ''',
];

void main() {
  sqfliteFfiInit();

  late Directory folder;
  late String jalur;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('saksi_warung_uji');
    jalur = '${folder.path}/saksi_warung.db';

    // Bangun basis data versi 3 pada berkas nyata.
    final lama = await databaseFactoryFfi.openDatabase(
      jalur,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          for (final ddl in _skemaVersi3) {
            await db.execute(ddl);
          }
        },
      ),
    );
    await lama.insert('operator_warung', {
      'id': 'op_pemilik',
      'nama_panggilan': 'PEMILIK',
      'aktif_sekarang': 1,
    });
    await lama.insert('master_barang', {
      'id': 'brg_lama',
      'nama_barang': 'Kopi Lama',
      'kategori': 'Minuman',
      'jenis_barang': 'KEMASAN',
      'satuan_dasar': 'Pcs',
      'hpp_terakhir': 1250.0,
      'batas_stok_minimum': 5.0,
      'stok_tercatat_dasar': 15.0,
      'aktif': 1,
      'dibuat_pada': '2026-01-01T00:00:00.000',
    });
    await lama.insert('satuan_barang', {
      'id': 'sat_lama',
      'id_barang': 'brg_lama',
      'nama_satuan': 'Pcs',
      'rasio_ke_dasar': 1.0,
      'harga_jual': 1500.0,
    });
    for (var i = 1; i <= 3; i++) {
      await lama.insert('buku_besar_stok', {
        'id': 'k$i',
        'id_barang': 'brg_lama',
        'id_operator': 'op_pemilik',
        'nama_operator_saat_itu': 'PEMILIK',
        'jenis_kejadian': 'KULAKAN_MASUK',
        'delta_satuan_dasar': 5.0,
        'stok_sebelum': (i - 1) * 5.0,
        'stok_sesudah': i * 5.0,
        'hpp_saat_kejadian': 1250.0,
        'catatan': 'kulakan lama',
        'waktu_kejadian': '2026-01-0${i}T08:00:00.000',
      });
    }
    await lama.close();
  });

  tearDown(() async {
    if (folder.existsSync()) await folder.delete(recursive: true);
  });

  test('berkas v3 naik ke v6 lewat onUpgrade yang sama dengan aplikasi', () async {
    // Jalur naik-versi disalin dari PengelolaBasisData.onUpgrade.
    final db = await databaseFactoryFfi.openDatabase(
      jalur,
      options: OpenDatabaseOptions(
        version: 6,
        onUpgrade: (db, lama, baru) async {
          if (lama < 4) await PengelolaBasisData.terapkanMigrasiVersi4(db);
          if (lama < 5) await PengelolaBasisData.terapkanMigrasiVersi5(db);
          if (lama < 6) await PengelolaBasisData.terapkanMigrasiVersi6(db);
        },
      ),
    );

    final versi = await db.rawQuery('PRAGMA user_version');
    expect((versi.first.values.first as num).toInt(), 6);

    final baris = await db.query('buku_besar_stok', orderBy: 'urutan_rantai ASC');
    expect(baris.length, 3);
    expect(baris.map((b) => b['urutan_rantai']), [1, 2, 3]);

    final ujung = await db.query('rantai_ujung', where: 'id = 1');
    expect((ujung.single['urutan'] as num).toInt(), 3);

    final repo = ImplementasiRepositoriAudit.denganPembuka(() async => db);
    final hasil = await repo.verifikasiRantaiBukuBesar();
    expect(hasil.sah, isTrue);
    expect(hasil.jumlahDiperiksa, 3);

    await db.close();
  });

  test('membuka ulang berkas yang sudah v6 tidak menjalankan migrasi lagi', () async {
    Future<Database> buka() => databaseFactoryFfi.openDatabase(
      jalur,
      options: OpenDatabaseOptions(
        version: 6,
        onUpgrade: (db, lama, baru) async {
          if (lama < 4) await PengelolaBasisData.terapkanMigrasiVersi4(db);
          if (lama < 5) await PengelolaBasisData.terapkanMigrasiVersi5(db);
          if (lama < 6) await PengelolaBasisData.terapkanMigrasiVersi6(db);
        },
      ),
    );

    final pertama = await buka();
    await pertama.close();

    final kedua = await buka();
    final baris = await kedua.query('buku_besar_stok');
    expect(baris.length, 3);
    final versi = await kedua.rawQuery('PRAGMA user_version');
    expect((versi.first.values.first as num).toInt(), 6);
    await kedua.close();
  });
}
