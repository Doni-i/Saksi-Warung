import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../basis_data/pengelola_basis_data.dart';

class LogAuditKunci {
  final String id;
  final String idOperator;
  final String jenisAktivitas;
  final String? keterangan;
  final DateTime waktuKejadian;

  const LogAuditKunci({
    required this.id,
    required this.idOperator,
    required this.jenisAktivitas,
    this.keterangan,
    required this.waktuKejadian,
  });

  factory LogAuditKunci.dariPetaSql(Map<String, Object?> peta) => LogAuditKunci(
    id: peta['id'] as String,
    idOperator: peta['id_operator'] as String,
    jenisAktivitas: peta['jenis_aktivitas'] as String,
    keterangan: peta['keterangan'] as String?,
    waktuKejadian: DateTime.parse(peta['waktu_kejadian'] as String),
  );
}

/// PIN tersimpan untuk satu operator.
class _PinOperator {
  final String hash;
  final String salt;
  final int iterasi;

  const _PinOperator({
    required this.hash,
    required this.salt,
    required this.iterasi,
  });
}

class PengelolaKunciAudit extends ChangeNotifier {
  static const _uuid = Uuid();

  /// Jumlah pengulangan PBKDF2. Disimpan bersama PIN agar dapat dinaikkan
  /// di kemudian hari tanpa membatalkan PIN yang sudah ada.
  static const int iterasiBawaan = 60000;

  /// Percobaan salah sebelum layar ditunda.
  static const int maksPercobaan = 5;

  /// Lama penundaan setelah batas percobaan terlampaui.
  static const Duration durasiPenundaan = Duration(seconds: 30);

  static const _awalanHash = 'hash_pin_audit_';
  static const _awalanSalt = 'salt_pin_audit_';
  static const _awalanIterasi = 'iterasi_pin_audit_';

  static const _kunciAuditAktif = 'kunci_audit_aktif';
  static const _kunciOtomatisLatar = 'kunci_otomatis_latar';
  static const _kunciTimeoutMenit = 'timeout_kunci_menit';
  static const _kunciGagalBeruntun = 'pin_gagal_beruntun';
  static const _kunciTertundaSampai = 'pin_tertunda_sampai';

  final Future<Database> Function() _buka;

  PengelolaKunciAudit()
      : _buka = (() => PengelolaBasisData.instansi.basisData);

  /// Konstruktor pengujian.
  PengelolaKunciAudit.denganPembuka(this._buka);

  final Map<String, _PinOperator> _pinPerOperator = {};

  bool kunciAuditAktif = false;
  bool kunciSaatLatarBelakang = true;
  int timeoutIdleMenit = 3; // 0 = nonaktif
  bool sedangTerkunci = false;
  int percobaanGagalBeruntun = 0;
  DateTime? _tertundaSampai;
  String? alasanTerkunciTerakhir;
  List<LogAuditKunci> riwayatLogAudit = [];

  Timer? _timerIdle;
  String _idOperatorTerakhir = 'op_pemilik';

  /// Apakah ada operator yang sudah memiliki PIN.
  bool get pinSudahDiatur => _pinPerOperator.isNotEmpty;

  bool pinSudahDiaturUntuk(String idOperator) =>
      _pinPerOperator.containsKey(idOperator);

  List<String> get operatorBerPin => _pinPerOperator.keys.toList();

  /// Sisa waktu penundaan bila percobaan salah telah melampaui batas.
  Duration? get sisaPenundaan {
    final sampai = _tertundaSampai;
    if (sampai == null) return null;
    final sisa = sampai.difference(DateTime.now());
    return sisa.isNegative ? null : sisa;
  }

  /// Menurunkan kunci dengan PBKDF2-HMAC-SHA256.
  ///
  /// Salt acak per instalasi membuat tabel pra-hitung tidak berguna, dan
  /// pengulangan membuat PIN empat digit tidak dapat ditebak seketika.
  static String turunkanPin(
    String pinMentah, {
    required String saltBase64,
    int iterasi = iterasiBawaan,
  }) {
    final kataSandi = utf8.encode(pinMentah.trim());
    final salt = base64Decode(saltBase64);
    final hmac = Hmac(sha256, kataSandi);
    final hasil = <int>[];
    var blok = 1;

    while (hasil.length < 32) {
      final awal = <int>[...salt, ...[
        (blok >> 24) & 0xFF,
        (blok >> 16) & 0xFF,
        (blok >> 8) & 0xFF,
        blok & 0xFF,
      ]];
      var u = hmac.convert(awal).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterasi; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      hasil.addAll(t);
      blok++;
    }

    return hasil.sublist(0, 32).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String buatSalt() {
    final acak = Random.secure();
    final byte = List<int>.generate(16, (_) => acak.nextInt(256));
    return base64Encode(byte);
  }

  /// Perbandingan waktu tetap, agar lama proses tidak membocorkan posisi
  /// karakter yang sudah benar.
  static bool _samaWaktuTetap(String a, String b) {
    if (a.length != b.length) return false;
    var beda = 0;
    for (var i = 0; i < a.length; i++) {
      beda |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return beda == 0;
  }

  Future<void> inisialisasi({String? idOperatorAwal}) async {
    if (idOperatorAwal != null && idOperatorAwal.isNotEmpty) {
      _idOperatorTerakhir = idOperatorAwal;
    }

    final db = await _buka();
    final rows = await db.query('pengaturan_sistem');

    final peta = <String, String>{
      for (final r in rows) r['kunci'] as String: r['nilai'] as String,
    };

    _pinPerOperator.clear();
    for (final entri in peta.entries) {
      if (!entri.key.startsWith(_awalanHash)) continue;
      final idOperator = entri.key.substring(_awalanHash.length);
      final salt = peta['$_awalanSalt$idOperator'];
      if (salt == null || salt.isEmpty) continue;
      final iterasi =
          int.tryParse(peta['$_awalanIterasi$idOperator'] ?? '') ?? iterasiBawaan;
      _pinPerOperator[idOperator] = _PinOperator(
        hash: entri.value,
        salt: salt,
        iterasi: iterasi,
      );
    }

    kunciAuditAktif = peta[_kunciAuditAktif] == 'true';
    kunciSaatLatarBelakang = peta[_kunciOtomatisLatar] != 'false';
    timeoutIdleMenit = int.tryParse(peta[_kunciTimeoutMenit] ?? '3') ?? 3;
    percobaanGagalBeruntun = int.tryParse(peta[_kunciGagalBeruntun] ?? '0') ?? 0;
    final tertunda = peta[_kunciTertundaSampai];
    _tertundaSampai = tertunda == null ? null : DateTime.tryParse(tertunda);

    // Kunci tanpa PIN tidak boleh mengunci aplikasi: itu berarti tidak ada
    // jalan masuk sama sekali.
    if (kunciAuditAktif && pinSudahDiatur) {
      sedangTerkunci = true;
      alasanTerkunciTerakhir = 'Verifikasi sesi awal Saksi Warung';
      await _catatLog(
        idOperator: _idOperatorTerakhir,
        jenisAktivitas: 'KUNCI_SESI_AWAL',
        keterangan: 'Aplikasi dibuka dalam mode kunci audit aktif',
      );
    } else {
      sedangTerkunci = false;
      if (kunciAuditAktif && !pinSudahDiatur) {
        await _catatLog(
          idOperator: _idOperatorTerakhir,
          jenisAktivitas: 'KUNCI_DIMATIKAN_OTOMATIS',
          keterangan: 'Kunci audit aktif tanpa PIN operator; kunci diabaikan',
        );
        kunciAuditAktif = false;
      }
      _mulaiUlangTimerIdle();
    }

    await muatLogAudit();
    notifyListeners();
  }

  Future<({bool berhasil, String pesan})> aturPinBaru({
    required String pinBaru,
    required String idOperator,
  }) async {
    final bersih = pinBaru.trim();
    if (!RegExp(r'^\d{4,6}$').hasMatch(bersih)) {
      return (berhasil: false, pesan: 'PIN Audit harus terdiri dari 4 sampai 6 digit angka.');
    }

    final salt = buatSalt();
    final hash = turunkanPin(bersih, saltBase64: salt);
    final db = await _buka();

    Future<void> simpan(String kunci, String nilai) => db.insert(
      'pengaturan_sistem',
      {'kunci': kunci, 'nilai': nilai},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await simpan('$_awalanHash$idOperator', hash);
    await simpan('$_awalanSalt$idOperator', salt);
    await simpan('$_awalanIterasi$idOperator', '$iterasiBawaan');
    await simpan(_kunciAuditAktif, 'true');
    await simpan(_kunciGagalBeruntun, '0');

    _pinPerOperator[idOperator] = _PinOperator(
      hash: hash,
      salt: salt,
      iterasi: iterasiBawaan,
    );
    kunciAuditAktif = true;
    _idOperatorTerakhir = idOperator;
    percobaanGagalBeruntun = 0;
    _tertundaSampai = null;
    sedangTerkunci = false;

    await _catatLog(
      idOperator: idOperator,
      jenisAktivitas: 'ATUR_PIN_AUDIT',
      keterangan: 'PIN layar audit diperbarui untuk penjaga ini',
    );
    await muatLogAudit();
    _mulaiUlangTimerIdle();
    notifyListeners();

    return (berhasil: true, pesan: 'PIN Kunci Audit berhasil disimpan & aktif.');
  }

  Future<({bool berhasil, String pesan})> nonaktifkanKunciDenganPin({
    required String pinVerifikasi,
    required String idOperator,
  }) async {
    final tersimpan = _pinPerOperator[idOperator];
    final cocok = tersimpan != null &&
        _samaWaktuTetap(
          turunkanPin(
            pinVerifikasi,
            saltBase64: tersimpan.salt,
            iterasi: tersimpan.iterasi,
          ),
          tersimpan.hash,
        );

    if (!cocok) {
      await _catatLog(
        idOperator: idOperator,
        jenisAktivitas: 'GAGAL_NONAKTIF_PIN',
        keterangan: 'Percobaan menonaktifkan kunci audit dengan PIN salah',
      );
      await muatLogAudit();
      return (berhasil: false, pesan: 'PIN salah. Kunci audit tetap aktif.');
    }

    final db = await _buka();
    await db.insert(
      'pengaturan_sistem',
      {'kunci': _kunciAuditAktif, 'nilai': 'false'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    kunciAuditAktif = false;
    sedangTerkunci = false;
    _timerIdle?.cancel();

    await _catatLog(
      idOperator: idOperator,
      jenisAktivitas: 'NONAKTIF_KUNCI_AUDIT',
      keterangan: 'Kunci layar audit dinonaktifkan oleh operator',
    );
    await muatLogAudit();
    notifyListeners();

    return (berhasil: true, pesan: 'Kunci layar audit dinonaktifkan.');
  }

  Future<void> setelKunciLatarBelakang(bool aktif) async {
    kunciSaatLatarBelakang = aktif;
    final db = await _buka();
    await db.insert(
      'pengaturan_sistem',
      {'kunci': _kunciOtomatisLatar, 'nilai': aktif ? 'true' : 'false'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  Future<void> setelTimeoutIdle(int menit) async {
    timeoutIdleMenit = menit;
    final db = await _buka();
    await db.insert(
      'pengaturan_sistem',
      {'kunci': _kunciTimeoutMenit, 'nilai': '$menit'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _mulaiUlangTimerIdle();
    notifyListeners();
  }

  Future<void> kunciSekarang({
    required String idOperator,
    required String jenisAktivitas,
    required String keterangan,
  }) async {
    if (!pinSudahDiatur) return;
    _idOperatorTerakhir = idOperator;
    _timerIdle?.cancel();
    sedangTerkunci = true;
    alasanTerkunciTerakhir = keterangan;

    await _catatLog(
      idOperator: idOperator,
      jenisAktivitas: jenisAktivitas,
      keterangan: keterangan,
    );
    await muatLogAudit();
    notifyListeners();
  }

  Future<({bool berhasil, String pesan})> verifikasiDanBuka({
    required String pinInput,
    required String idOperatorPembuka,
  }) async {
    final sisa = sisaPenundaan;
    if (sisa != null) {
      return (
        berhasil: false,
        pesan: 'Terlalu banyak percobaan. Coba lagi dalam ${sisa.inSeconds} detik.',
      );
    }

    final tersimpan = _pinPerOperator[idOperatorPembuka];
    if (tersimpan == null) {
      return (
        berhasil: false,
        pesan: 'PIN untuk penjaga ini belum diatur.',
      );
    }

    final cocok = _samaWaktuTetap(
      turunkanPin(
        pinInput,
        saltBase64: tersimpan.salt,
        iterasi: tersimpan.iterasi,
      ),
      tersimpan.hash,
    );

    if (cocok) {
      sedangTerkunci = false;
      percobaanGagalBeruntun = 0;
      _tertundaSampai = null;
      alasanTerkunciTerakhir = null;
      _idOperatorTerakhir = idOperatorPembuka;

      await _simpanStatusPercobaan();
      await _catatLog(
        idOperator: idOperatorPembuka,
        jenisAktivitas: 'DIBUKA_PIN',
        keterangan: 'Layar audit dibuka dengan PIN valid',
      );
      await muatLogAudit();
      _mulaiUlangTimerIdle();
      notifyListeners();
      return (berhasil: true, pesan: 'Layar dibuka.');
    }

    percobaanGagalBeruntun += 1;
    if (percobaanGagalBeruntun >= maksPercobaan) {
      _tertundaSampai = DateTime.now().add(durasiPenundaan);
      percobaanGagalBeruntun = 0;
    }
    await _simpanStatusPercobaan();
    await _catatLog(
      idOperator: idOperatorPembuka,
      jenisAktivitas: 'GAGAL_PIN',
      keterangan: 'Percobaan buka PIN gagal',
    );
    await muatLogAudit();
    notifyListeners();

    final tertunda = sisaPenundaan;
    return (
      berhasil: false,
      pesan: tertunda != null
          ? 'PIN salah. Layar ditunda ${tertunda.inSeconds} detik.'
          : 'PIN salah — percobaan dicatat ke log audit.',
    );
  }

  Future<void> _simpanStatusPercobaan() async {
    final db = await _buka();

    Future<void> simpan(String kunci, String nilai) => db.insert(
      'pengaturan_sistem',
      {'kunci': kunci, 'nilai': nilai},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await simpan(_kunciGagalBeruntun, '$percobaanGagalBeruntun');
    await simpan(_kunciTertundaSampai, _tertundaSampai?.toIso8601String() ?? '');
  }

  void catatInteraksiPengguna({required String idOperatorAktif}) {
    _idOperatorTerakhir = idOperatorAktif;
    if (sedangTerkunci || !kunciAuditAktif || !pinSudahDiatur) return;
    _mulaiUlangTimerIdle();
  }

  Future<void> tanganiPerubahanLifecycle(
    AppLifecycleState state, {
    required String idOperatorAktif,
  }) async {
    _idOperatorTerakhir = idOperatorAktif;
    if (!kunciAuditAktif || !pinSudahDiatur || !kunciSaatLatarBelakang || sedangTerkunci) {
      return;
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      await kunciSekarang(
        idOperator: idOperatorAktif,
        jenisAktivitas: 'DIKUNCI_LATAR_BELAKANG',
        keterangan: 'Terkunci otomatis saat aplikasi keluar/layar mati',
      );
    }
  }

  void _mulaiUlangTimerIdle() {
    _timerIdle?.cancel();
    if (!kunciAuditAktif || !pinSudahDiatur || sedangTerkunci || timeoutIdleMenit <= 0) {
      return;
    }
    _timerIdle = Timer(Duration(minutes: timeoutIdleMenit), () {
      kunciSekarang(
        idOperator: _idOperatorTerakhir,
        jenisAktivitas: 'DIKUNCI_OTOMATIS_IDLE',
        keterangan: 'Terkunci otomatis setelah $timeoutIdleMenit menit tanpa aktivitas',
      );
    });
  }

  Future<void> _catatLog({
    required String idOperator,
    required String jenisAktivitas,
    required String keterangan,
  }) async {
    final db = await _buka();
    await db.insert('log_audit_kunci', {
      'id': _uuid.v4(),
      'id_operator': idOperator,
      'jenis_aktivitas': jenisAktivitas,
      'keterangan': keterangan,
      'waktu_kejadian': DateTime.now().toIso8601String(),
    });
  }

  Future<void> muatLogAudit({int batas = 25}) async {
    final db = await _buka();
    final rows = await db.query(
      'log_audit_kunci',
      orderBy: 'waktu_kejadian DESC',
      limit: batas,
    );
    riwayatLogAudit = rows.map(LogAuditKunci.dariPetaSql).toList();
  }

  @override
  void dispose() {
    _timerIdle?.cancel();
    super.dispose();
  }
}
