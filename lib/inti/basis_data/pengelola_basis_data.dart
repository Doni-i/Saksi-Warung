import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../keamanan/rantai_buku_besar.dart';

class PengelolaBasisData {
  PengelolaBasisData._internal();
  static final PengelolaBasisData instansi = PengelolaBasisData._internal();

  Database? _db;
  String? _jalurBerkas;

  Future<Database> get basisData async {
    if (_db != null && _db!.isOpen) return _db!;
    await inisialisasi();
    return _db!;
  }

  String get jalurBerkasAktif => _jalurBerkas ?? '';

  Future<void> inisialisasi() async {
    final direktori = await getApplicationDocumentsDirectory();
    _jalurBerkas = p.join(direktori.path, 'saksi_warung.db');

    _db = await openDatabase(
      _jalurBerkas!,
      version: 6,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode=WAL;');
        await db.execute('PRAGMA foreign_keys = ON;');
      },
      onCreate: (db, version) async {
        await _buatSkema(db);
        await _isiDataAwal(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _buatTabelAuditKunci(db);
          await db.insert(
            'pengaturan_sistem',
            {'kunci': 'kunci_audit_aktif', 'nilai': 'false'},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          await db.insert(
            'pengaturan_sistem',
            {'kunci': 'kunci_otomatis_latar', 'nilai': 'true'},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          await db.insert(
            'pengaturan_sistem',
            {'kunci': 'timeout_kunci_menit', 'nilai': '3'},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        if (oldVersion < 3) {
          await _migrasiKeVersi3(db);
        }
        if (oldVersion < 4) {
          await _migrasiKeVersi4(db);
        }
        if (oldVersion < 5) {
          await _migrasiKeVersi5(db);
        }
        if (oldVersion < 6) {
          await _migrasiKeVersi6(db);
        }
      },
    );
  }

  Future<void> tutupBasisData() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }

  Future<void> _migrasiKeVersi3(Database db) async {
    await db.execute(
      'ALTER TABLE master_barang ADD COLUMN stok_tercatat_dasar REAL NOT NULL DEFAULT 0.0;',
    );
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN stok_sebelum REAL;');
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN stok_sesudah REAL;');
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN nama_operator_saat_itu TEXT;');

    await _buatTabelPerubahanMaster(db);
    await _buatIndeksAudit(db);

    // Backfill running stock snapshots chronologically per item
    final daftarOperator = await db.query('operator_warung');
    final petaOperator = <String, String>{
      for (final op in daftarOperator)
        op['id'] as String: op['nama_panggilan'] as String,
    };

    final daftarBarang = await db.query('master_barang', columns: ['id']);
    for (final b in daftarBarang) {
      final idBarang = b['id'] as String;
      final kejadian = await db.query(
        'buku_besar_stok',
        where: 'id_barang = ?',
        whereArgs: [idBarang],
        orderBy: 'waktu_kejadian ASC, rowid ASC',
      );

      double saldoBerjalan = 0.0;
      for (final k in kejadian) {
        final delta = (k['delta_satuan_dasar'] as num).toDouble();
        final sebelum = saldoBerjalan;
        final sesudah = sebelum + delta;
        saldoBerjalan = sesudah;

        final idOp = k['id_operator'] as String;
        await db.update(
          'buku_besar_stok',
          {
            'stok_sebelum': sebelum,
            'stok_sesudah': sesudah,
            'nama_operator_saat_itu': petaOperator[idOp] ?? idOp,
          },
          where: 'id = ?',
          whereArgs: [k['id']],
        );
      }

      // Barang tanpa satu pun baris buku besar tidak boleh dinolkan:
      // tidak ada sumber yang sah untuk menyimpulkan saldonya.
      if (kejadian.isEmpty) continue;

      await db.update(
        'master_barang',
        {'stok_tercatat_dasar': saldoBerjalan},
        where: 'id = ?',
        whereArgs: [idBarang],
      );
    }
  }

  /// Versi 4 menormalkan dokumen transaksi menjadi kepala dokumen
  /// (`nota_penjualan`) dan rincian (`nota_detail`), serta mengikat
  /// buku besar stok ke dokumen dan operator melalui foreign key.
  static Future<void> _migrasiKeVersi4(Database db) async {
    await db.execute(
      "ALTER TABLE nota_penjualan ADD COLUMN jenis_nota TEXT NOT NULL DEFAULT 'PENJUALAN';",
    );
    await db.execute('ALTER TABLE nota_penjualan ADD COLUMN id_nota_asal TEXT;');

    await _buatTabelNotaDetail(db);
    await _isiRincianNotaLama(db);
    await _bangunUlangBukuBesarStok(db);

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_nota_penjualan_waktu
      ON nota_penjualan(waktu_transaksi DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_nota_penjualan_jenis
      ON nota_penjualan(jenis_nota);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_referensi
      ON buku_besar_stok(id_referensi);
    ''');
  }

  /// Versi 5 menandatangani seluruh baris buku besar dalam satu rantai hash
  /// dan mengikat log audit kunci ke tabel operator.
  static Future<void> _migrasiKeVersi5(Database db) async {
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN urutan_rantai INTEGER;');
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN hash_sebelum TEXT;');
    await db.execute('ALTER TABLE buku_besar_stok ADD COLUMN hash_self TEXT;');

    // Penandatanganan tidak dilakukan di sini: v6 akan menandatangani ulang
    // seluruh baris sekaligus, sehingga basis data lama tidak dibayar dua kali.
    await _bangunUlangLogAuditKunci(db);

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_buku_stok_urutan
      ON buku_besar_stok(urutan_rantai);
    ''');
  }

  static Future<void> _bangunUlangLogAuditKunci(Database db) async {
    await db.insert(
      'operator_warung',
      {'id': 'op_pemilik', 'nama_panggilan': 'PEMILIK', 'aktif_sekarang': 0},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    await db.execute('''
      CREATE TABLE log_audit_kunci_baru (
        id TEXT PRIMARY KEY,
        id_operator TEXT NOT NULL REFERENCES operator_warung(id),
        jenis_aktivitas TEXT NOT NULL,
        keterangan TEXT,
        waktu_kejadian TEXT NOT NULL
      )
    ''');

    await db.execute('''
      INSERT INTO log_audit_kunci_baru (id, id_operator, jenis_aktivitas, keterangan, waktu_kejadian)
      SELECT
        l.id,
        CASE WHEN o.id IS NULL THEN 'op_pemilik' ELSE l.id_operator END,
        l.jenis_aktivitas,
        l.keterangan,
        l.waktu_kejadian
      FROM log_audit_kunci l
      LEFT JOIN operator_warung o ON o.id = l.id_operator
    ''');

    await db.execute('DROP TABLE log_audit_kunci;');
    await db.execute('ALTER TABLE log_audit_kunci_baru RENAME TO log_audit_kunci;');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_log_audit_kunci_waktu
      ON log_audit_kunci(waktu_kejadian DESC);
    ''');
  }

  static Future<void> _buatTabelNotaDetail(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS nota_detail (
        id TEXT PRIMARY KEY,
        id_nota TEXT NOT NULL REFERENCES nota_penjualan(id) ON DELETE CASCADE,
        id_barang TEXT NOT NULL REFERENCES master_barang(id),
        nama_satuan TEXT NOT NULL,
        kuantitas REAL NOT NULL,
        harga_satuan REAL NOT NULL,
        subtotal REAL NOT NULL,
        urutan INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_nota_detail_nota
      ON nota_detail(id_nota);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_nota_detail_barang
      ON nota_detail(id_barang);
    ''');
  }

  /// Rincian nota lama dibangun ulang dari buku besar stok.
  /// Harga satuan hanya dapat dipastikan bila dokumen hanya memuat satu baris;
  /// selain itu dipakai harga pokok saat kejadian agar subtotal tidak mengarang.
  static Future<void> _isiRincianNotaLama(Database db) async {
    final notaRows = await db.query('nota_penjualan');
    for (final nota in notaRows) {
      final idNota = nota['id'] as String;
      final kejadian = await db.rawQuery('''
        SELECT b.*, m.satuan_dasar
        FROM buku_besar_stok b
        LEFT JOIN master_barang m ON m.id = b.id_barang
        WHERE b.id_referensi = ? AND b.jenis_kejadian = 'PENJUALAN_KELUAR'
        ORDER BY b.waktu_kejadian ASC, b.rowid ASC
      ''', [idNota]);

      if (kejadian.isEmpty) continue;

      final totalDokumen = (nota['total_tagihan'] as num).toDouble();
      final tunggal = kejadian.length == 1;

      for (var i = 0; i < kejadian.length; i++) {
        final baris = kejadian[i];
        final delta = (baris['delta_satuan_dasar'] as num).toDouble();
        final kuantitas = delta.abs();
        final hpp = (baris['hpp_saat_kejadian'] as num?)?.toDouble();
        final hargaSatuan = tunggal && kuantitas > 0
            ? totalDokumen / kuantitas
            : (hpp ?? 0.0);

        await db.insert('nota_detail', {
          'id': 'nd_${idNota}_$i',
          'id_nota': idNota,
          'id_barang': baris['id_barang'] as String,
          'nama_satuan': (baris['satuan_dasar'] as String?) ?? 'Pcs',
          'kuantitas': kuantitas,
          'harga_satuan': hargaSatuan,
          'subtotal': kuantitas * hargaSatuan,
          'urutan': i,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
  }

  /// Buku besar stok dibangun ulang agar memiliki foreign key ke operator
  /// dan ke dokumen nota. Referensi yang menggantung dinolkan, operator yang
  /// tidak dikenal dikembalikan ke operator pemilik.
  static Future<void> _bangunUlangBukuBesarStok(Database db) async {
    await db.insert(
      'operator_warung',
      // Sengaja tidak dijadikan operator aktif agar tidak ada dua operator
      // aktif ketika basis data lama sudah memiliki operator lain.
      {'id': 'op_pemilik', 'nama_panggilan': 'PEMILIK', 'aktif_sekarang': 0},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    await db.execute('''
      CREATE TABLE buku_besar_stok_baru (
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
    ''');

    await db.execute('''
      INSERT INTO buku_besar_stok_baru (
        id, id_barang, id_operator, nama_operator_saat_itu, jenis_kejadian,
        delta_satuan_dasar, stok_sebelum, stok_sesudah, hpp_saat_kejadian,
        id_referensi, catatan, waktu_kejadian
      )
      SELECT
        b.id,
        b.id_barang,
        CASE WHEN o.id IS NULL THEN 'op_pemilik' ELSE b.id_operator END,
        b.nama_operator_saat_itu,
        b.jenis_kejadian,
        b.delta_satuan_dasar,
        b.stok_sebelum,
        b.stok_sesudah,
        b.hpp_saat_kejadian,
        CASE WHEN n.id IS NULL THEN NULL ELSE b.id_referensi END,
        b.catatan,
        b.waktu_kejadian
      FROM buku_besar_stok b
      LEFT JOIN operator_warung o ON o.id = b.id_operator
      LEFT JOIN nota_penjualan n ON n.id = b.id_referensi
    ''');

    await db.execute('DROP TABLE buku_besar_stok;');
    await db.execute('ALTER TABLE buku_besar_stok_baru RENAME TO buku_besar_stok;');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_waktu_id
      ON buku_besar_stok(waktu_kejadian DESC, id DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_barang_waktu
      ON buku_besar_stok(id_barang, waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_operator_waktu
      ON buku_besar_stok(id_operator, waktu_kejadian DESC);
    ''');
  }

  /// Titik masuk pembuatan skema awal yang dipakai pengujian.
  static Future<void> terapkanSkemaAwal(Database db) async {
    await _buatSkema(db);
    await _isiDataAwal(db);
  }

  /// Titik masuk migrasi versi 6 yang dipakai pengujian.
  static Future<void> terapkanMigrasiVersi6(Database db) => _migrasiKeVersi6(db);

  /// Versi 6 mengembalikan buku besar ke bentuk tambah-saja:
  /// hash disimpan sebagai BLOB 32 byte, tanpa foreign key tambahan pada
  /// tabel panas, dan ujung rantai dipindahkan ke tabel satu baris sehingga
  /// penambahan baris tidak menelusuri tabel.
  static Future<void> _migrasiKeVersi6(Database db) async {
    await db.execute('''
      CREATE TABLE buku_besar_stok_v6 (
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
        waktu_kejadian TEXT NOT NULL,
        urutan_rantai INTEGER,
        hash_sebelum BLOB,
        hash_self BLOB
      )
    ''');

    await db.execute('''
      INSERT INTO buku_besar_stok_v6 (
        id, id_barang, id_operator, nama_operator_saat_itu, jenis_kejadian,
        delta_satuan_dasar, stok_sebelum, stok_sesudah, hpp_saat_kejadian,
        id_referensi, catatan, waktu_kejadian
      )
      SELECT
        id, id_barang, id_operator, nama_operator_saat_itu, jenis_kejadian,
        delta_satuan_dasar, stok_sebelum, stok_sesudah, hpp_saat_kejadian,
        id_referensi, catatan, waktu_kejadian
      FROM buku_besar_stok
    ''');

    await db.execute('DROP TABLE buku_besar_stok;');
    await db.execute('ALTER TABLE buku_besar_stok_v6 RENAME TO buku_besar_stok;');

    await _buatTabelRantaiUjung(db);
    await _tandatanganiUlangBukuBesar(db);

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_buku_stok_urutan
      ON buku_besar_stok(urutan_rantai);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_waktu_id
      ON buku_besar_stok(waktu_kejadian DESC, id DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_barang_waktu
      ON buku_besar_stok(id_barang, waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_operator_waktu
      ON buku_besar_stok(id_operator, waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_referensi
      ON buku_besar_stok(id_referensi);
    ''');
  }

  /// Menandatangani ulang seluruh baris lama dengan memori terbatas.
  ///
  /// Biaya waktunya sekali jalan dan sebanding dengan jumlah baris yang sudah
  /// ada; biaya memori tetap karena dibaca per halaman menurut rowid.
  static Future<void> _tandatanganiUlangBukuBesar(Database db) async {
    const ukuranHalaman = 1000;
    var hashSebelum = RantaiBukuBesar.hashAwal;
    var urutan = 1;
    var rowidTerakhir = 0;

    while (true) {
      final halaman = await db.rawQuery(
        'SELECT rowid AS rid, * FROM buku_besar_stok WHERE rowid > ? '
        'ORDER BY rowid ASC LIMIT $ukuranHalaman',
        [rowidTerakhir],
      );
      if (halaman.isEmpty) break;

      for (final baris in halaman) {
        final hashSelf = RantaiBukuBesar.hashBaris(
          baris,
          hashSebelum: hashSebelum,
          urutan: urutan,
        );
        await db.update(
          'buku_besar_stok',
          {
            'urutan_rantai': urutan,
            'hash_sebelum': Uint8List.fromList(hashSebelum),
            'hash_self': Uint8List.fromList(hashSelf),
          },
          where: 'rowid = ?',
          whereArgs: [baris['rid']],
        );
        hashSebelum = hashSelf;
        urutan++;
      }

      rowidTerakhir = halaman.last['rid'] as int;
      if (halaman.length < ukuranHalaman) break;
    }

    await db.insert('rantai_ujung', {
      'id': 1,
      'urutan': urutan - 1,
      'hash': Uint8List.fromList(hashSebelum),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> _buatTabelRantaiUjung(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rantai_ujung (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        urutan INTEGER NOT NULL,
        hash BLOB NOT NULL
      )
    ''');
    await db.insert('rantai_ujung', {
      'id': 1,
      'urutan': 0,
      'hash': Uint8List.fromList(RantaiBukuBesar.hashAwal),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Titik masuk migrasi versi 5 yang dipakai pengujian.
  static Future<void> terapkanMigrasiVersi5(Database db) => _migrasiKeVersi5(db);

  /// Titik masuk migrasi versi 4 yang dipakai pengujian.
  static Future<void> terapkanMigrasiVersi4(Database db) => _migrasiKeVersi4(db);

  static Future<void> _buatTabelAuditKunci(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS log_audit_kunci (
        id TEXT PRIMARY KEY,
        id_operator TEXT NOT NULL REFERENCES operator_warung(id),
        jenis_aktivitas TEXT NOT NULL,
        keterangan TEXT,
        waktu_kejadian TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_log_audit_kunci_waktu
      ON log_audit_kunci(waktu_kejadian DESC);
    ''');
  }

  static Future<void> _buatTabelPerubahanMaster(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS log_perubahan_master (
        id TEXT PRIMARY KEY,
        entitas TEXT NOT NULL,
        id_entitas TEXT NOT NULL,
        nama_entitas_saat_itu TEXT NOT NULL,
        jenis_aksi TEXT NOT NULL,
        id_operator TEXT NOT NULL,
        nama_operator_saat_itu TEXT NOT NULL,
        ringkasan_perubahan TEXT NOT NULL,
        nilai_lama_json TEXT,
        nilai_baru_json TEXT,
        waktu_kejadian TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _buatIndeksAudit(Database db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_waktu_id
      ON buku_besar_stok(waktu_kejadian DESC, id DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_barang_waktu
      ON buku_besar_stok(id_barang, waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_buku_stok_operator_waktu
      ON buku_besar_stok(id_operator, waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_log_master_waktu
      ON log_perubahan_master(waktu_kejadian DESC);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_log_master_entitas_waktu
      ON log_perubahan_master(id_entitas, waktu_kejadian DESC);
    ''');
  }

  static Future<void> _buatSkema(Database db) async {
    await db.execute('''
      CREATE TABLE operator_warung (
        id TEXT PRIMARY KEY,
        nama_panggilan TEXT NOT NULL,
        aktif_sekarang INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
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
    ''');

    await db.execute('''
      CREATE TABLE satuan_barang (
        id TEXT PRIMARY KEY,
        id_barang TEXT NOT NULL REFERENCES master_barang(id) ON DELETE CASCADE,
        nama_satuan TEXT NOT NULL,
        rasio_ke_dasar REAL NOT NULL,
        harga_jual REAL NOT NULL
      )
    ''');

    await db.execute('''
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
        waktu_kejadian TEXT NOT NULL,
        urutan_rantai INTEGER,
        hash_sebelum BLOB,
        hash_self BLOB
      )
    ''');

    await db.execute('''
      CREATE TABLE makro_transaksi (
        id TEXT PRIMARY KEY,
        label_tombol TEXT NOT NULL,
        id_barang TEXT NOT NULL REFERENCES master_barang(id) ON DELETE CASCADE,
        nama_satuan TEXT NOT NULL,
        kuantitas_bawaan REAL NOT NULL DEFAULT 1.0,
        harga_satuan_bawaan REAL NOT NULL,
        urutan_tampil INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE nota_penjualan (
        id TEXT PRIMARY KEY,
        jenis_nota TEXT NOT NULL DEFAULT 'PENJUALAN',
        id_nota_asal TEXT REFERENCES nota_penjualan(id),
        id_operator TEXT NOT NULL,
        metode_bayar TEXT NOT NULL,
        id_pelanggan_kasbon TEXT,
        total_tagihan REAL NOT NULL,
        nominal_kasbon REAL NOT NULL DEFAULT 0.0,
        waktu_transaksi TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE pelanggan_kasbon (
        id TEXT PRIMARY KEY,
        nama TEXT NOT NULL,
        limit_kredit REAL NOT NULL DEFAULT 0.0,
        dibuat_pada TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE buku_besar_kasbon (
        id TEXT PRIMARY KEY,
        id_pelanggan TEXT NOT NULL REFERENCES pelanggan_kasbon(id),
        id_nota TEXT,
        jenis_mutasi TEXT NOT NULL,
        nominal REAL NOT NULL,
        keterangan TEXT NOT NULL,
        waktu_mutasi TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE pengaturan_sistem (
        kunci TEXT PRIMARY KEY,
        nilai TEXT NOT NULL
      )
    ''');

    await _buatTabelAuditKunci(db);
    await _buatTabelPerubahanMaster(db);
    await _buatTabelNotaDetail(db);
    await _buatTabelRantaiUjung(db);
    await _buatIndeksAudit(db);

    await db.execute('''
      CREATE INDEX idx_satuan_barang_id
      ON satuan_barang(id_barang);
    ''');
    await db.execute('''
      CREATE INDEX idx_nota_penjualan_waktu
      ON nota_penjualan(waktu_transaksi DESC);
    ''');
    await db.execute('''
      CREATE INDEX idx_nota_penjualan_jenis
      ON nota_penjualan(jenis_nota);
    ''');
    await db.execute('''
      CREATE INDEX idx_buku_stok_referensi
      ON buku_besar_stok(id_referensi);
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX idx_buku_stok_urutan
      ON buku_besar_stok(urutan_rantai);
    ''');
  }

  static Future<void> _isiDataAwal(Database db) async {
    final sekarang = DateTime.now().toIso8601String();

    await db.insert('operator_warung', {
      'id': 'op_pemilik',
      'nama_panggilan': 'PEMILIK',
      'aktif_sekarang': 1,
    });
    await db.insert('operator_warung', {
      'id': 'op_keluarga_1',
      'nama_panggilan': 'KELUARGA 1',
      'aktif_sekarang': 0,
    });

    await db.insert('pengaturan_sistem', {'kunci': 'tema', 'nilai': 'Dark'});
    await db.insert('pengaturan_sistem', {'kunci': 'bahasa', 'nilai': 'BAHASA INDONESIA'});
    // Mitra tidak memakai kasbon, jadi modul itu dimatikan secara bawaan.
    await db.insert('pengaturan_sistem', {'kunci': 'fitur_kasbon_aktif', 'nilai': 'false'});
    await db.insert('pengaturan_sistem', {'kunci': 'retensi_log_hari', 'nilai': '365'});
    await db.insert('pengaturan_sistem', {'kunci': 'kunci_audit_aktif', 'nilai': 'false'});
    await db.insert('pengaturan_sistem', {'kunci': 'kunci_otomatis_latar', 'nilai': 'true'});
    await db.insert('pengaturan_sistem', {'kunci': 'timeout_kunci_menit', 'nilai': '3'});

    final barangContoh = <Map<String, Object?>>[
      // ---------- Barang yang dijual ----------
      {
        'id': 'brg_es_cecek',
        'nama_barang': 'Es Cecek',
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Bungkus',
        'hpp_terakhir': 1100.0,
        'batas_stok_minimum': 25.0,
        'satuan': [
          {'id': 'sat_cecek_bks', 'nama_satuan': 'Bungkus', 'rasio_ke_dasar': 1.0, 'harga_jual': 2500.0},
          {'id': 'sat_cecek_pak', 'nama_satuan': 'Pak', 'rasio_ke_dasar': 10.0, 'harga_jual': 23000.0},
        ],
        'makro': {
          'id': 'mkr_1',
          'label_tombol': 'Es Cecek (1 Bungkus)',
          'nama_satuan': 'Bungkus',
          'kuantitas_bawaan': 1.0,
          'harga_satuan_bawaan': 2500.0,
          'urutan_tampil': 1,
        },
      },
      {
        'id': 'brg_es_teh',
        'nama_barang': 'Es Teh',
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Bungkus',
        'hpp_terakhir': 800.0,
        'batas_stok_minimum': 15.0,
        'satuan': [
          {'id': 'sat_esteh_bks', 'nama_satuan': 'Bungkus', 'rasio_ke_dasar': 1.0, 'harga_jual': 3000.0},
        ],
        'makro': {
          'id': 'mkr_2',
          'label_tombol': 'Es Teh (1 Bungkus)',
          'nama_satuan': 'Bungkus',
          'kuantitas_bawaan': 1.0,
          'harga_satuan_bawaan': 3000.0,
          'urutan_tampil': 2,
        },
      },
      {
        'id': 'brg_minuman_sachet',
        'nama_barang': 'Minuman Sachet Instan',
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Sachet',
        'hpp_terakhir': 950.0,
        'batas_stok_minimum': 20.0,
        'satuan': [
          {'id': 'sat_sachet_pcs', 'nama_satuan': 'Sachet', 'rasio_ke_dasar': 1.0, 'harga_jual': 2000.0},
          {'id': 'sat_sachet_rcg', 'nama_satuan': 'Renceng', 'rasio_ke_dasar': 10.0, 'harga_jual': 18500.0},
        ],
        'makro': {
          'id': 'mkr_3',
          'label_tombol': 'Minuman Sachet (1 Sachet)',
          'nama_satuan': 'Sachet',
          'kuantitas_bawaan': 1.0,
          'harga_satuan_bawaan': 2000.0,
          'urutan_tampil': 3,
        },
      },
      {
        'id': 'brg_chiki',
        'nama_barang': 'Chiki / Makanan Ringan',
        'kategori': 'Makanan Ringan',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Bungkus',
        'hpp_terakhir': 2600.0,
        'batas_stok_minimum': 15.0,
        'satuan': [
          {'id': 'sat_chiki_bks', 'nama_satuan': 'Bungkus', 'rasio_ke_dasar': 1.0, 'harga_jual': 3500.0},
          {'id': 'sat_chiki_rcg', 'nama_satuan': 'Renceng', 'rasio_ke_dasar': 10.0, 'harga_jual': 32000.0},
        ],
        'makro': {
          'id': 'mkr_4',
          'label_tombol': 'Chiki (1 Bungkus)',
          'nama_satuan': 'Bungkus',
          'kuantitas_bawaan': 1.0,
          'harga_satuan_bawaan': 3500.0,
          'urutan_tampil': 4,
        },
      },
      {
        'id': 'brg_air_minum',
        'nama_barang': 'Air Minum Kemasan',
        'kategori': 'Minuman',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Botol',
        'hpp_terakhir': 2700.0,
        'batas_stok_minimum': 12.0,
        'satuan': [
          {'id': 'sat_air_btl', 'nama_satuan': 'Botol', 'rasio_ke_dasar': 1.0, 'harga_jual': 4000.0},
          {'id': 'sat_air_dus', 'nama_satuan': 'Dus', 'rasio_ke_dasar': 24.0, 'harga_jual': 88000.0},
        ],
        'makro': {
          'id': 'mkr_5',
          'label_tombol': 'Air Minum (1 Botol)',
          'nama_satuan': 'Botol',
          'kuantitas_bawaan': 1.0,
          'harga_satuan_bawaan': 4000.0,
          'urutan_tampil': 5,
        },
      },
      // ---------- Bahan: dibeli sendiri, bukan untuk dijual ----------
      // Harga jual 0 menandakan barang ini tidak diperdagangkan, sehingga
      // margin tidak dihitung dan bobotnya dialihkan pada perhitungan SPK.
      {
        'id': 'brg_gula_pasir',
        'nama_barang': 'Gula Pasir',
        'kategori': 'Bahan',
        'jenis_barang': 'CURAH',
        'satuan_dasar': 'Gram',
        'hpp_terakhir': 16.0,
        'batas_stok_minimum': 2000.0,
        'satuan': [
          {'id': 'sat_gula_grm', 'nama_satuan': 'Gram', 'rasio_ke_dasar': 1.0, 'harga_jual': 0.0},
          {'id': 'sat_gula_kg', 'nama_satuan': 'Kg', 'rasio_ke_dasar': 1000.0, 'harga_jual': 0.0},
        ],
      },
      {
        'id': 'brg_teh_tubruk',
        'nama_barang': 'Teh Tubruk',
        'kategori': 'Bahan',
        'jenis_barang': 'CURAH',
        'satuan_dasar': 'Gram',
        'hpp_terakhir': 12.0,
        'batas_stok_minimum': 500.0,
        'satuan': [
          {'id': 'sat_teh_grm', 'nama_satuan': 'Gram', 'rasio_ke_dasar': 1.0, 'harga_jual': 0.0},
          {'id': 'sat_teh_bks', 'nama_satuan': 'Bungkus', 'rasio_ke_dasar': 100.0, 'harga_jual': 0.0},
        ],
      },
      {
        'id': 'brg_es_batu',
        'nama_barang': 'Es Batu',
        'kategori': 'Bahan',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Bungkus',
        'hpp_terakhir': 350.0,
        'batas_stok_minimum': 30.0,
        'satuan': [
          {'id': 'sat_es_bks', 'nama_satuan': 'Bungkus', 'rasio_ke_dasar': 1.0, 'harga_jual': 0.0},
          {'id': 'sat_es_pack', 'nama_satuan': 'Pack', 'rasio_ke_dasar': 10.0, 'harga_jual': 0.0},
        ],
      },
      {
        'id': 'brg_kantong_plastik',
        'nama_barang': 'Kantong Plastik',
        'kategori': 'Bahan',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Lembar',
        'hpp_terakhir': 28.0,
        'batas_stok_minimum': 100.0,
        'satuan': [
          {'id': 'sat_kantong_lbr', 'nama_satuan': 'Lembar', 'rasio_ke_dasar': 1.0, 'harga_jual': 0.0},
          {'id': 'sat_kantong_pack', 'nama_satuan': 'Pack', 'rasio_ke_dasar': 50.0, 'harga_jual': 0.0},
        ],
      },
      {
        'id': 'brg_sedotan',
        'nama_barang': 'Sedotan',
        'kategori': 'Bahan',
        'jenis_barang': 'KEMASAN',
        'satuan_dasar': 'Batang',
        'hpp_terakhir': 15.0,
        'batas_stok_minimum': 200.0,
        'satuan': [
          {'id': 'sat_sedotan_btg', 'nama_satuan': 'Batang', 'rasio_ke_dasar': 1.0, 'harga_jual': 0.0},
          {'id': 'sat_sedotan_pack', 'nama_satuan': 'Pack', 'rasio_ke_dasar': 100.0, 'harga_jual': 0.0},
        ],
      },
    ];

    for (final item in barangContoh) {
      await db.insert('master_barang', {
        'id': item['id'],
        'kode_sku': null,
        'nama_barang': item['nama_barang'],
        'kategori': item['kategori'],
        'jenis_barang': item['jenis_barang'],
        'satuan_dasar': item['satuan_dasar'],
        'hpp_terakhir': item['hpp_terakhir'],
        'batas_stok_minimum': item['batas_stok_minimum'],
        'stok_tercatat_dasar': 0.0,
        'aktif': 1,
        'dibuat_pada': sekarang,
      });

      final daftarSatuan = item['satuan'] as List;
      for (final s in daftarSatuan) {
        await db.insert('satuan_barang', {
          'id': s['id'],
          'id_barang': item['id'],
          'nama_satuan': s['nama_satuan'],
          'rasio_ke_dasar': s['rasio_ke_dasar'],
          'harga_jual': s['harga_jual'],
        });
      }

      // Hanya barang yang dijual mendapat pintasan laci.
      final makro = item['makro'];
      if (makro is! Map) continue;
      await db.insert('makro_transaksi', {
        'id': makro['id'],
        'label_tombol': makro['label_tombol'],
        'id_barang': item['id'],
        'nama_satuan': makro['nama_satuan'],
        'kuantitas_bawaan': makro['kuantitas_bawaan'],
        'harga_satuan_bawaan': makro['harga_satuan_bawaan'],
        'urutan_tampil': makro['urutan_tampil'],
      });
    }
  }
}