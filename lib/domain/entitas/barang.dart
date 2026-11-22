import 'satuan_barang.dart';

abstract class Barang {
  final String id;
  final String? kodeSku;
  final String namaBarang;
  final String kategori;
  final String satuanDasar;
  final double? hppTerakhir;
  final double batasStokMinimum;
  final double stokTercatatDasar;
  final int jumlahAnomaliTercatat;
  final bool aktif;
  final List<SatuanBarang> daftarSatuan;

  const Barang({
    required this.id,
    this.kodeSku,
    required this.namaBarang,
    required this.kategori,
    required this.satuanDasar,
    this.hppTerakhir,
    required this.batasStokMinimum,
    this.stokTercatatDasar = 0.0,
    this.jumlahAnomaliTercatat = 0,
    this.aktif = true,
    this.daftarSatuan = const [],
  });

  String get jenisBarang;
  bool get apakahStokMenipis => stokTercatatDasar <= batasStokMinimum;
  bool get apakahStokMinus => stokTercatatDasar < 0.0;

  bool get punyaSatuan => daftarSatuan.isNotEmpty;

  double? get valuasiModalTercatat =>
      hppTerakhir != null ? stokTercatatDasar * hppTerakhir! : null;

  /// Mencari satuan terdaftar tanpa melempar kesalahan.
  SatuanBarang? cariSatuanOpsional(String namaSatuan) {
    final dicari = namaSatuan.trim().toLowerCase();
    for (final satuan in daftarSatuan) {
      if (satuan.namaSatuan.toLowerCase() == dicari) return satuan;
    }
    return null;
  }

  /// Mengembalikan satuan terdaftar.
  ///
  /// Tidak ada satuan pengganti: nama satuan yang salah harus terlihat sebagai
  /// kesalahan, bukan diam-diam dihitung sebagai harga nol.
  SatuanBarang cariSatuan(String namaSatuan) {
    final satuan = cariSatuanOpsional(namaSatuan);
    if (satuan == null) {
      throw ArgumentError.value(
        namaSatuan,
        'namaSatuan',
        'Satuan tidak terdaftar pada barang "$namaBarang"',
      );
    }
    return satuan;
  }

  /// Konversi kuantitas satuan apa pun ke satuan dasar, murni memakai
  /// [SatuanBarang.rasioKeDasar]. Tidak ada asumsi bawaan seperti kg = 1000.
  double konversiKeDasar(double kuantitas, String namaSatuan) =>
      cariSatuan(namaSatuan).konversiKeSatuanDasar(kuantitas);

  double hitungPenguranganDasar(double kuantitasJual, String namaSatuan) =>
      konversiKeDasar(kuantitasJual, namaSatuan);

  double hitungTotalHarga(
    double kuantitasJual,
    String namaSatuan, {
    double? hargaOverride,
  }) {
    if (hargaOverride != null) return kuantitasJual * hargaOverride;
    return kuantitasJual * cariSatuan(namaSatuan).hargaJual;
  }

  /// Satu pintu perhitungan penjualan.
  ///
  /// Satuan dicari secara ketat lewat [cariSatuan], lalu delta persediaan dan
  /// nilai uang diturunkan dari satuan yang sama. Pemanggil cukup menangani
  /// satu kegagalan: satuan tidak terdaftar.
  ({SatuanBarang satuan, double deltaDasar, double total}) rencanaPenjualan(
    double kuantitas,
    String namaSatuan, {
    double? hargaOverride,
  }) {
    final satuan = cariSatuan(namaSatuan);
    return (
      satuan: satuan,
      deltaDasar: hitungPenguranganDasar(kuantitas, namaSatuan),
      total: hitungTotalHarga(kuantitas, namaSatuan, hargaOverride: hargaOverride),
    );
  }

  Map<String, Object?> kePetaSqlMaster(String waktuBuat) => {
    'id': id,
    'kode_sku': kodeSku,
    'nama_barang': namaBarang,
    'kategori': kategori,
    'jenis_barang': jenisBarang,
    'satuan_dasar': satuanDasar,
    'hpp_terakhir': hppTerakhir,
    'batas_stok_minimum': batasStokMinimum,
    'aktif': aktif ? 1 : 0,
    'dibuat_pada': waktuBuat,
  };
}

class BarangKemasan extends Barang {
  const BarangKemasan({
    required super.id,
    super.kodeSku,
    required super.namaBarang,
    required super.kategori,
    required super.satuanDasar,
    super.hppTerakhir,
    required super.batasStokMinimum,
    super.stokTercatatDasar,
    super.jumlahAnomaliTercatat,
    super.aktif,
    super.daftarSatuan,
  });

  @override
  String get jenisBarang => 'KEMASAN';
}

class BarangCurah extends Barang {
  const BarangCurah({
    required super.id,
    super.kodeSku,
    required super.namaBarang,
    required super.kategori,
    required super.satuanDasar,
    super.hppTerakhir,
    required super.batasStokMinimum,
    super.stokTercatatDasar,
    super.jumlahAnomaliTercatat,
    super.aktif,
    super.daftarSatuan,
  });

  @override
  String get jenisBarang => 'CURAH';
}
