import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_audit.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_inventaris.dart';
import 'package:saksi_warung/data/repositori/implementasi_repositori_transaksi.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/catat_stok_masuk.dart';
import 'package:saksi_warung/domain/kasus_penggunaan/eksekusi_transaksi_makro.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:saksi_warung/inti/keamanan/pemeliharaan_log.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixture_uji.dart';


/// Skema versi 4 secukupnya, untuk menguji migrasi versi 5.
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
    id_operator TEXT NOT NULL REFERENCES operator_warung(id),
    nama_operator_saat_itu TEXT,
    jenis_kejadian TEXT NOT NULL,
    delta_satuan_dasar REAL NOT NULL,
    stok_sebelum REAL,
    stok_sesudah REAL,
    hpp_saat_kejadian REAL,
    id_referensi TEXT REFERENCES nota_penjualan(id) ON DELETE SET NULL,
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

  Future<void> catatKulakan({double kuantitas = 10}) async {
    final catatMasuk = CatatStokMasuk(repoInventaris, repoTransaksi);
    await catatMasuk.jalankan(
      idBarang: idBarangUji,
      namaSatuan: 'Pcs',
      kuantitasMasuk: kuantitas,
      totalHargaKulakan: 12500,
    );
  }

  tearDown(() async {
    await db.close();
  });

  group('rantai buku besar', () {
    setUp(siapkanSkemaBaru);

    test('baris baru langsung membentuk rantai utuh', () async {
      await catatKulakan();
      final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
      await eksekusi.jalankan(idBarang: idBarangUji, namaSatuan: 'Pcs', kuantitas: 2, metodeBayar: 'TUNAI');

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isTrue);
      expect(hasil.jumlahDiperiksa, 2);
      expect(hasil.urutanRusak, isNull);
    });

    test('mengubah isi baris membuat rantai terputus pada baris itu', () async {
      await catatKulakan();
      final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
      await eksekusi.jalankan(idBarang: idBarangUji, namaSatuan: 'Pcs', kuantitas: 2, metodeBayar: 'TUNAI');

      // Perubahan senyap pada baris kedua.
      await db.rawUpdate(
        'UPDATE buku_besar_stok SET delta_satuan_dasar = -1 WHERE id IN (SELECT id FROM buku_besar_stok ORDER BY urutan_rantai ASC LIMIT 1 OFFSET 1)',
      );

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isFalse);
      expect(hasil.urutanRusak, 2);
      expect(hasil.pesan, contains('berubah setelah ditandatangani'));
    });

    test('menghapus baris di tengah terdeteksi sebagai lubang nomor urut', () async {
      await catatKulakan();
      final eksekusi = EksekusiTransaksiMakro(repoInventaris, repoTransaksi);
      await eksekusi.jalankan(idBarang: idBarangUji, namaSatuan: 'Pcs', kuantitas: 2, metodeBayar: 'TUNAI');
      await eksekusi.jalankan(idBarang: idBarangUji, namaSatuan: 'Pcs', kuantitas: 1, metodeBayar: 'TUNAI');

      await db.rawDelete(
        'DELETE FROM buku_besar_stok WHERE urutan_rantai = 2',
      );

      final hasil = await repoAudit.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isFalse);
      expect(hasil.pesan, contains('Rantai terputus'));
    });

    test('nomor urut rantai tidak pernah dipakai dua kali', () async {
      await catatKulakan();
      final baris = await db.query('buku_besar_stok', orderBy: 'urutan_rantai ASC');
      final urutan = baris.map((b) => b['urutan_rantai'] as int).toList();
      expect(urutan, [1]);
      expect(urutan.toSet().length, urutan.length);
    });
  });

  group('konsistensi saldo', () {
    setUp(siapkanSkemaBaru);

    test('saldo data induk yang diubah di luar pencatatan terdeteksi', () async {
      await catatKulakan();
      var selisih = await repoAudit.periksaKonsistensiStok();
      expect(selisih, isEmpty);

      await db.rawUpdate(
        'UPDATE master_barang SET stok_tercatat_dasar = 999 WHERE id = ?',
        [idBarangUji],
      );

      selisih = await repoAudit.periksaKonsistensiStok();
      expect(selisih.length, 1);
      expect(selisih.first.idBarang, idBarangUji);
      expect(selisih.first.stokTercatat, 999);
      expect(selisih.first.stokTerhitung, 10);
    });
  });

  group('penyaring tanggal', () {
    setUp(siapkanSkemaBaru);

    test('menyaring satu hari mengembalikan hanya kejadian hari itu', () async {
      await catatKulakan();
      await db.rawUpdate(
        "UPDATE buku_besar_stok SET waktu_kejadian = '2026-03-01T08:00:00.000'",
      );
      await catatKulakan(kuantitas: 5);
      await db.rawUpdate(
        "UPDATE buku_besar_stok SET waktu_kejadian = '2026-03-02T08:00:00.000' WHERE urutan_rantai = 2",
      );

      final hariPertama = await repoAudit.ambilTimelineAudit(
        filterTanggalIso: '2026-03-01',
      );
      expect(hariPertama.length, 1);

      final hariKedua = await repoAudit.ambilTimelineAudit(
        filterTanggalIso: '2026-03-02',
      );
      expect(hariKedua.length, 1);

      final hariKosong = await repoAudit.ambilTimelineAudit(
        filterTanggalIso: '2026-03-03',
      );
      expect(hariKosong, isEmpty);
    });
  });

  group('pemeliharaan log', () {
    setUp(siapkanSkemaBaru);

    test('hanya log pendukung yang dipangkas, buku besar utuh', () async {
      await catatKulakan();

      await db.insert('log_perubahan_master', {
        'id': 'lama',
        'entitas': 'BARANG',
        'id_entitas': idBarangUji,
        'nama_entitas_saat_itu': 'Kopi',
        'jenis_aksi': 'UBAH',
        'id_operator': 'op_pemilik',
        'nama_operator_saat_itu': 'PEMILIK',
        'ringkasan_perubahan': 'contoh',
        'nilai_lama_json': null,
        'nilai_baru_json': null,
        'waktu_kejadian': '2024-01-01T00:00:00.000',
      });
      await db.insert('log_audit_kunci', {
        'id': 'kunci_lama',
        'id_operator': 'op_pemilik',
        'jenis_aktivitas': 'DIKUNCI_MANUAL',
        'keterangan': 'contoh',
        'waktu_kejadian': '2024-01-01T00:00:00.000',
      });

      final terhapus = await PemeliharaanLog.bersihkanLogLama(
        hariOverride: 365,
        basisData: db,
      );
      expect(terhapus, 2);

      expect(await db.query('log_perubahan_master'), isEmpty);
      expect(await db.query('log_audit_kunci'), isEmpty);
      expect(await db.query('buku_besar_stok'), isNotEmpty);
    });
  });

  group('migrasi versi 5', () {
    test('baris lama ditandatangani dan log kunci terikat operator', () async {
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
        'nama_barang': 'Kopi',
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Pcs',
        'batas_stok_minimum': 5.0,
        'stok_tercatat_dasar': 0.0,
        'aktif': 1,
        'dibuat_pada': '2026-01-01T00:00:00.000',
      });
      for (var i = 1; i <= 3; i++) {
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
      await db.insert('log_audit_kunci', {
        'id': 'ka',
        'id_operator': 'op_tidak_ada',
        'jenis_aktivitas': 'DIKUNCI_MANUAL',
        'keterangan': 'contoh',
        'waktu_kejadian': '2026-01-01T08:00:00.000',
      });

      await PengelolaBasisData.terapkanMigrasiVersi5(db);
      await PengelolaBasisData.terapkanMigrasiVersi6(db);

      final baris = await db.query('buku_besar_stok', orderBy: 'urutan_rantai ASC');
      expect(baris.map((b) => b['urutan_rantai']), [1, 2, 3]);
      expect(baris.every((b) => (b['hash_self'] as List).length == 32), isTrue);

      final repo = ImplementasiRepositoriAudit.denganPembuka(() async => db);
      final hasil = await repo.verifikasiRantaiBukuBesar();
      expect(hasil.sah, isTrue);
      expect(hasil.jumlahDiperiksa, 3);

      final logKunci = await db.query('log_audit_kunci');
      expect(logKunci.single['id_operator'], 'op_pemilik');

      final fk = await db.rawQuery('PRAGMA foreign_key_list(log_audit_kunci)');
      expect(fk.map((f) => f['table']).toSet(), contains('operator_warung'));
    });
  });
}
