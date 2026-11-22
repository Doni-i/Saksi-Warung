class HasilEvaluasiAhp {
  final List<double> bobotTernormalisasi;
  final double lambdaMaks;
  final double consistencyIndex;
  final double consistencyRatio;
  final bool konsisten;

  /// Rasio konsistensi hanya bermakna untuk n >= 3 karena RI Saaty bernilai 0
  /// pada n = 1 dan n = 2.
  final bool rasioDapatDihitung;

  const HasilEvaluasiAhp({
    required this.bobotTernormalisasi,
    required this.lambdaMaks,
    required this.consistencyIndex,
    required this.consistencyRatio,
    required this.konsisten,
    required this.rasioDapatDihitung,
  });
}

class KalkulatorBobotAhp {
  /// Ambang konsistensi Saaty.
  static const double batasKonsisten = 0.10;

  /// Random Index Saaty untuk n = 1..10.
  static const List<double> randomIndex = [
    0.0,
    0.0,
    0.58,
    0.90,
    1.12,
    1.24,
    1.32,
    1.41,
    1.45,
    1.49,
  ];

  static int get ukuranMaksimum => randomIndex.length;

  /// Kriteria baku 4x4:
  /// [0] Kecepatan Keluar 7 Hari (Velocity)
  /// [1] Urgensi Stok Menipis / Minus
  /// [2] Margin Keuntungan (Kondisional jika HPP tersedia)
  /// [3] Frekuensi Anomali / Drift Stok
  static List<List<double>> matriksBawaan() => [
    [1.0, 1.0, 3.0, 2.0],
    [1.0, 1.0, 3.0, 2.0],
    [1 / 3, 1 / 3, 1.0, 0.5],
    [0.5, 0.5, 2.0, 1.0],
  ];

  /// Memeriksa apakah matriks layak dihitung: persegi, berukuran 1..10,
  /// dan seluruh sel bernilai positif serta berhingga.
  static bool matriksSah(List<List<double>> matriks) {
    final n = matriks.length;
    if (n == 0 || n > ukuranMaksimum) return false;
    for (final baris in matriks) {
      if (baris.length != n) return false;
      for (final nilai in baris) {
        if (!nilai.isFinite || nilai <= 0) return false;
      }
    }
    return true;
  }

  HasilEvaluasiAhp hitungBobot(List<List<double>> matriks) {
    final n = matriks.length;
    if (n == 0) {
      return const HasilEvaluasiAhp(
        bobotTernormalisasi: [],
        lambdaMaks: 0.0,
        consistencyIndex: 0.0,
        consistencyRatio: 0.0,
        konsisten: true,
        rasioDapatDihitung: false,
      );
    }

    if (n > ukuranMaksimum) {
      throw ArgumentError.value(
        n,
        'matriks',
        'Jumlah kriteria melebihi tabel Random Index (maksimum $ukuranMaksimum).',
      );
    }
    if (!matriksSah(matriks)) {
      throw ArgumentError(
        'Matriks perbandingan harus persegi dengan seluruh sel bernilai positif dan berhingga.',
      );
    }

    // 1. Jumlah setiap kolom
    final jumlahKolom = List<double>.filled(n, 0.0);
    for (int j = 0; j < n; j++) {
      for (int i = 0; i < n; i++) {
        jumlahKolom[j] += matriks[i][j];
      }
    }

    // 2. Normalisasi matriks & rata-rata baris (vektor eigen prioritas)
    final bobot = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) {
      double jumlahBaris = 0.0;
      for (int j = 0; j < n; j++) {
        jumlahBaris += matriks[i][j] / jumlahKolom[j];
      }
      bobot[i] = jumlahBaris / n;
    }

    // 3. Lambda Maks, CI, dan CR
    double lambdaMaks = 0.0;
    for (int i = 0; i < n; i++) {
      double jumlahKali = 0.0;
      for (int j = 0; j < n; j++) {
        jumlahKali += matriks[i][j] * bobot[j];
      }
      if (bobot[i] > 0) {
        lambdaMaks += jumlahKali / bobot[i];
      }
    }
    lambdaMaks /= n;

    final ci = n > 1 ? (lambdaMaks - n) / (n - 1) : 0.0;
    final ri = randomIndex[n - 1];
    // Rasio dilaporkan apa adanya; tidak dibatasi agar ketidakonsistenan
    // ekstrem tetap terlihat oleh pengguna.
    final cr = ri > 0 ? ci / ri : 0.0;

    return HasilEvaluasiAhp(
      bobotTernormalisasi: bobot,
      lambdaMaks: lambdaMaks,
      consistencyIndex: ci,
      consistencyRatio: cr,
      konsisten: cr < batasKonsisten,
      rasioDapatDihitung: ri > 0,
    );
  }
}
