class HasilVerifikasiRantai {
  final bool sah;
  final int jumlahDiperiksa;
  final int? urutanRusak;
  final String pesan;
  final String? hashUjung;

  const HasilVerifikasiRantai({
    required this.sah,
    required this.jumlahDiperiksa,
    this.urutanRusak,
    required this.pesan,
    this.hashUjung,
  });

  factory HasilVerifikasiRantai.utuh({
    required int jumlahDiperiksa,
    required String hashUjung,
  }) =>
      HasilVerifikasiRantai(
        sah: true,
        jumlahDiperiksa: jumlahDiperiksa,
        pesan: jumlahDiperiksa == 0
            ? 'Buku besar masih kosong, belum ada yang perlu diperiksa.'
            : 'Rantai utuh pada $jumlahDiperiksa baris buku besar.',
        hashUjung: hashUjung,
      );

  factory HasilVerifikasiRantai.terputus({
    required int jumlahDiperiksa,
    required int urutanRusak,
    required String pesan,
    String? hashUjung,
  }) =>
      HasilVerifikasiRantai(
        sah: false,
        jumlahDiperiksa: jumlahDiperiksa,
        urutanRusak: urutanRusak,
        pesan: pesan,
        hashUjung: hashUjung,
      );
}

class SelisihStokTercatat {
  final String idBarang;
  final String namaBarang;
  final String satuanDasar;
  final double stokTercatat;
  final double stokTerhitung;

  const SelisihStokTercatat({
    required this.idBarang,
    required this.namaBarang,
    required this.satuanDasar,
    required this.stokTercatat,
    required this.stokTerhitung,
  });

  double get selisih => stokTercatat - stokTerhitung;

  String get ringkasan =>
      '${stokTercatat.toStringAsFixed(1)} vs ${stokTerhitung.toStringAsFixed(1)} $satuanDasar';
}
