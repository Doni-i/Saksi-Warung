import '../entitas/akun_kasbon.dart';
import '../entitas/kejadian_stok.dart';
import '../entitas/makro_transaksi.dart';
import '../entitas/nota_penjualan.dart';

abstract class KontrakRepositoriTransaksi {
  Future<List<MakroTransaksi>> ambilSemuaMakro();
  Future<void> simpanMakro(MakroTransaksi makro);
  Future<void> hapusMakro(String idMakro);

  /// Menyimpan satu dokumen transaksi secara atomik: kepala dokumen,
  /// rincian baris, akibat persediaan, dan mutasi kasbon.
  Future<void> eksekusiTransaksiAtomik({
    required String idNota,
    required String idOperator,
    required String metodeBayar,
    required double totalTagihan,
    required double nominalKasbon,
    String? idPelangganKasbon,
    required String keteranganNota,
    required List<KejadianStok> daftarKejadianStok,
    required List<BarisNota> daftarBarisNota,
    String jenisNota = JenisNota.penjualan,
    String? idNotaAsal,
  });

  Future<NotaPenjualan?> ambilNota(String idNota);

  Future<double> hitungTotalOmzetHariIni();

  Future<List<OperatorWarung>> ambilDaftarOperator();
  Future<OperatorWarung> ambilOperatorAktif();
  Future<void> gantiOperatorAktif(String idOperator);
  Future<void> tambahOperatorBaru(String namaPanggilan);

  Future<List<AkunKasbon>> ambilDaftarPelangganKasbon();
  Future<void> tambahPelangganKasbon(String nama, double limitKredit);
  Future<void> catatPembayaranKasbon(String idPelanggan, double nominal, String keterangan);
}
