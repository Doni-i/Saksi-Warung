import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/inti/basis_data/pengelola_basis_data.dart';
import 'package:saksi_warung/inti/keamanan/layanan_cadangan_lokal.dart';
import 'package:saksi_warung/inti/keamanan/pengelola_kunci_audit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('penurunan PIN', () {
    test('hasil sama untuk PIN dan salt yang sama', () {
      final salt = PengelolaKunciAudit.buatSalt();
      final a = PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt);
      final b = PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt);
      expect(a, b);
      expect(a.length, 64);
    });

    test('salt berbeda membuat PIN sama menghasilkan turunan berbeda', () {
      final a = PengelolaKunciAudit.turunkanPin(
        '1234',
        saltBase64: PengelolaKunciAudit.buatSalt(),
      );
      final b = PengelolaKunciAudit.turunkanPin(
        '1234',
        saltBase64: PengelolaKunciAudit.buatSalt(),
      );
      expect(a, isNot(b));
    });

    test('PIN berbeda menghasilkan turunan berbeda', () {
      final salt = PengelolaKunciAudit.buatSalt();
      expect(
        PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt),
        isNot(PengelolaKunciAudit.turunkanPin('4321', saltBase64: salt)),
      );
    });

    test('jumlah pengulangan mempengaruhi hasil, sehingga dapat dinaikkan', () {
      final salt = PengelolaKunciAudit.buatSalt();
      expect(
        PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt, iterasi: 1000),
        isNot(PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt, iterasi: 2000)),
      );
    });
  });

  group('kode pemulihan cadangan', () {
    test('kunci dapat ditulis dan dibaca kembali', () {
      final kunci = List<int>.generate(32, (i) => i);
      final kode = LayananCadanganLokal.kodeDariKunci(kunci);
      expect(LayananCadanganLokal.kunciDariKode(kode), kunci);
    });

    test('kode dapat ditulis tanpa pemisah', () {
      final kunci = List<int>.filled(32, 171);
      final kode = LayananCadanganLokal.kodeDariKunci(kunci);
      final tanpaPemisah = kode.replaceAll('-', '').toLowerCase();
      expect(LayananCadanganLokal.kunciDariKode(tanpaPemisah), kunci);
    });

    test('kode dengan panjang salah ditolak', () {
      expect(
        () => LayananCadanganLokal.kunciDariKode('ABCD-1234'),
        throwsFormatException,
      );
    });
  });

  group('PIN per operator', () {
    late Database db;

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await db.execute('PRAGMA foreign_keys = ON;');
      await PengelolaBasisData.terapkanSkemaAwal(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<PengelolaKunciAudit> buatPengelola() async {
      final pk = PengelolaKunciAudit.denganPembuka(() async => db);
      await pk.inisialisasi(idOperatorAwal: 'op_pemilik');
      return pk;
    }

    test('PIN hanya berlaku untuk operator yang mengaturnya', () async {
      final pk = await buatPengelola();
      final hasil = await pk.aturPinBaru(pinBaru: '1234', idOperator: 'op_pemilik');
      expect(hasil.berhasil, isTrue);

      expect(pk.pinSudahDiaturUntuk('op_pemilik'), isTrue);
      expect(pk.pinSudahDiaturUntuk('op_keluarga_1'), isFalse);

      final salahOperator = await pk.verifikasiDanBuka(
        pinInput: '1234',
        idOperatorPembuka: 'op_keluarga_1',
      );
      expect(salahOperator.berhasil, isFalse);
      expect(salahOperator.pesan, contains('belum diatur'));
    });

    test('PIN benar membuka, PIN salah ditolak', () async {
      final pk = await buatPengelola();
      await pk.aturPinBaru(pinBaru: '1234', idOperator: 'op_pemilik');

      final salah = await pk.verifikasiDanBuka(
        pinInput: '9999',
        idOperatorPembuka: 'op_pemilik',
      );
      expect(salah.berhasil, isFalse);

      final benar = await pk.verifikasiDanBuka(
        pinInput: '1234',
        idOperatorPembuka: 'op_pemilik',
      );
      expect(benar.berhasil, isTrue);
      expect(pk.sedangTerkunci, isFalse);
    });

    test('PIN bertahan setelah aplikasi dibuka ulang', () async {
      final pertama = await buatPengelola();
      await pertama.aturPinBaru(pinBaru: '2468', idOperator: 'op_pemilik');

      final kedua = await buatPengelola();
      expect(kedua.pinSudahDiaturUntuk('op_pemilik'), isTrue);

      final hasil = await kedua.verifikasiDanBuka(
        pinInput: '2468',
        idOperatorPembuka: 'op_pemilik',
      );
      expect(hasil.berhasil, isTrue);
    });

    test('percobaan salah berulang menunda layar dan bertahan setelah mulai ulang', () async {
      final pk = await buatPengelola();
      await pk.aturPinBaru(pinBaru: '1234', idOperator: 'op_pemilik');

      for (var i = 0; i < PengelolaKunciAudit.maksPercobaan; i++) {
        await pk.verifikasiDanBuka(pinInput: '0000', idOperatorPembuka: 'op_pemilik');
      }

      expect(pk.sisaPenundaan, isNotNull);

      final tertunda = await pk.verifikasiDanBuka(
        pinInput: '1234',
        idOperatorPembuka: 'op_pemilik',
      );
      expect(tertunda.berhasil, isFalse);
      expect(tertunda.pesan, contains('Coba lagi'));

      // Penundaan tersimpan, bukan sekadar di memori.
      final pkBaru = await buatPengelola();
      expect(pkBaru.sisaPenundaan, isNotNull);
    });

    test('kunci aktif tanpa PIN tidak mengunci aplikasi', () async {
      await db.insert(
        'pengaturan_sistem',
        {'kunci': 'kunci_audit_aktif', 'nilai': 'true'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final pk = await buatPengelola();
      expect(pk.sedangTerkunci, isFalse);
      expect(pk.kunciAuditAktif, isFalse);
    });
  });
}
