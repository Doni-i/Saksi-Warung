class ArusPersediaanBarang {
  final String idBarang;
  final String namaBarang;
  final String satuanDasar;
  final double masuk;
  final double keluar;

  const ArusPersediaanBarang({
    required this.idBarang,
    required this.namaBarang,
    required this.satuanDasar,
    required this.masuk,
    required this.keluar,
  });

  /// Selisih bersih mutasi selama periode.
  double get bersih => masuk - keluar;

  bool get adaMutasi => masuk > 0 || keluar > 0;
}
