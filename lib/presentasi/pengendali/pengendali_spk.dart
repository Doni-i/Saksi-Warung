import 'package:flutter/foundation.dart';
import '../../domain/kasus_penggunaan/hitung_prioritas_kulakan.dart';
import '../../domain/repositori/kontrak_repositori_spk.dart';
import '../../domain/spk/kalkulator_bobot_ahp.dart';

class PengendaliSpk extends ChangeNotifier {
  final KontrakRepositoriSpk _repoSpk;
  final HitungPrioritasKulakan _hitungPrioritas;

  PengendaliSpk(this._repoSpk, this._hitungPrioritas);

  List<List<double>> matriksAhp = KalkulatorBobotAhp.matriksBawaan();
  LaporanSpkKulakan? laporanTerbaru;
  bool sedangMenghitung = false;

  /// Skala perbandingan yang tersedia pada layar SPK.
  static const List<double> skalaLakuVsMargin = [1.0, 3.0, 5.0, 1 / 3];

  /// Menyesuaikan sel [0][2] ke skala yang benar-benar ada di daftar pilihan.
  /// Tanpa ini, nilai lain yang sah secara AHP dapat membuat komponen
  /// dropdown gagal dipasang.
  static List<List<double>> sesuaikanSkalaDropdown(List<List<double>> matriks) {
    if (matriks.isEmpty || matriks.first.length < 3) return matriks;
    final nilai = matriks[0][2];
    final sudahCocok =
        skalaLakuVsMargin.any((skala) => (skala - nilai).abs() < 1e-9);
    if (sudahCocok) return matriks;

    final terdekat = skalaLakuVsMargin.reduce(
      (a, b) => (a - nilai).abs() <= (b - nilai).abs() ? a : b,
    );
    final disalin = matriks.map((baris) => List<double>.from(baris)).toList();
    disalin[0][2] = terdekat;
    disalin[2][0] = 1.0 / terdekat;
    return disalin;
  }

  static bool _samaMatriks(List<List<double>> a, List<List<double>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length) return false;
      for (var j = 0; j < a[i].length; j++) {
        if ((a[i][j] - b[i][j]).abs() > 1e-9) return false;
      }
    }
    return true;
  }

  Future<void> muatDanHitung() async {
    sedangMenghitung = true;
    notifyListeners();

    final tersimpan = await _repoSpk.muatMatriksPerbandinganAhp();
    matriksAhp = sesuaikanSkalaDropdown(tersimpan);
    if (!_samaMatriks(tersimpan, matriksAhp)) {
      await _repoSpk.simpanMatriksPerbandinganAhp(matriksAhp);
    }
    laporanTerbaru = await _hitungPrioritas.jalankan();

    sedangMenghitung = false;
    notifyListeners();
  }

  Future<void> perbaruiPreferensiPasangan(int baris, int kolom, double skalaSaaty) async {
    if (baris == kolom || skalaSaaty <= 0) return;
    matriksAhp[baris][kolom] = skalaSaaty;
    matriksAhp[kolom][baris] = 1.0 / skalaSaaty;

    await _repoSpk.simpanMatriksPerbandinganAhp(matriksAhp);
    await muatDanHitung();
  }

  Future<void> resetMatriksBawaan() async {
    matriksAhp = KalkulatorBobotAhp.matriksBawaan();
    await _repoSpk.simpanMatriksPerbandinganAhp(matriksAhp);
    await muatDanHitung();
  }
}