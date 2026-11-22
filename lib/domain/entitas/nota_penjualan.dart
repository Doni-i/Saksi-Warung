/// Dokumen transaksi dan rinciannya.
///
/// Model data dinormalisasi menjadi tiga lapis:
/// 1. [NotaPenjualan] — kepala dokumen: siapa, kapan, metode bayar, jenis dokumen.
/// 2. [BarisNota] — rincian dokumen: barang, satuan, kuantitas, harga, subtotal.
/// 3. `buku_besar_stok` — akibat persediaan dari tiap baris.
///
/// Total pada kepala dokumen bersifat turunan dari rincian
/// (lihat [NotaPenjualan.subtotalBaris]); nilainya tetap disimpan
/// agar penagihan dan laporan tidak perlu menjumlah ulang setiap saat.
abstract final class JenisNota {
  /// Dokumen penjualan biasa: persediaan keluar.
  static const String penjualan = 'PENJUALAN';

  /// Dokumen koreksi atas dokumen penjualan: persediaan kembali masuk.
  static const String koreksi = 'KOREKSI';

  /// Dokumen retur dari pembeli: persediaan kembali masuk.
  static const String retur = 'RETUR';

  static const List<String> semua = [penjualan, koreksi, retur];

  static bool mengurangiPersediaan(String jenis) => jenis == penjualan;
}

class BarisNota {
  final String id;
  final String idNota;
  final String idBarang;
  final String namaSatuan;
  final double kuantitas;
  final double hargaSatuan;
  final int urutan;

  const BarisNota({
    required this.id,
    required this.idNota,
    required this.idBarang,
    required this.namaSatuan,
    required this.kuantitas,
    required this.hargaSatuan,
    this.urutan = 0,
  });

  double get subtotal => kuantitas * hargaSatuan;

  Map<String, Object?> kePetaSql() => {
    'id': id,
    'id_nota': idNota,
    'id_barang': idBarang,
    'nama_satuan': namaSatuan,
    'kuantitas': kuantitas,
    'harga_satuan': hargaSatuan,
    'subtotal': subtotal,
    'urutan': urutan,
  };

  factory BarisNota.dariPetaSql(Map<String, Object?> peta) => BarisNota(
    id: peta['id'] as String,
    idNota: peta['id_nota'] as String,
    idBarang: peta['id_barang'] as String,
    namaSatuan: peta['nama_satuan'] as String,
    kuantitas: (peta['kuantitas'] as num).toDouble(),
    hargaSatuan: (peta['harga_satuan'] as num).toDouble(),
    urutan: (peta['urutan'] as num?)?.toInt() ?? 0,
  );
}

class NotaPenjualan {
  final String id;
  final String jenisNota;
  final String? idNotaAsal;
  final String idOperator;
  final String metodeBayar;
  final String? idPelangganKasbon;
  final double totalTagihan;
  final double nominalKasbon;
  final DateTime waktuTransaksi;
  final List<BarisNota> baris;

  const NotaPenjualan({
    required this.id,
    required this.jenisNota,
    this.idNotaAsal,
    required this.idOperator,
    required this.metodeBayar,
    this.idPelangganKasbon,
    required this.totalTagihan,
    required this.nominalKasbon,
    required this.waktuTransaksi,
    this.baris = const [],
  });

  double get subtotalBaris =>
      baris.fold<double>(0.0, (jumlah, item) => jumlah + item.subtotal);

  bool get dapatDikoreksi =>
      jenisNota == JenisNota.penjualan && nominalKasbon <= 0.0 && baris.isNotEmpty;

  factory NotaPenjualan.dariPetaSql(
    Map<String, Object?> peta,
    List<BarisNota> baris,
  ) => NotaPenjualan(
    id: peta['id'] as String,
    jenisNota: (peta['jenis_nota'] as String?) ?? JenisNota.penjualan,
    idNotaAsal: peta['id_nota_asal'] as String?,
    idOperator: peta['id_operator'] as String,
    metodeBayar: peta['metode_bayar'] as String,
    idPelangganKasbon: peta['id_pelanggan_kasbon'] as String?,
    totalTagihan: (peta['total_tagihan'] as num).toDouble(),
    nominalKasbon: (peta['nominal_kasbon'] as num?)?.toDouble() ?? 0.0,
    waktuTransaksi: DateTime.parse(peta['waktu_transaksi'] as String),
    baris: baris,
  );
}
