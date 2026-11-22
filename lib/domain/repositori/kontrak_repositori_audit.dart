import '../entitas/entri_audit.dart';
import '../entitas/integritas_buku_besar.dart';

abstract class KontrakRepositoriAudit {
  Future<List<RingkasanHarianAudit>> ambilRingkasanHarianAudit({int jumlahHari = 30});

  Future<int> hitungPerhatianMingguIni();

  Future<List<EntriJejakAudit>> ambilTimelineAudit({
    KategoriAudit kategori = KategoriAudit.semua,
    String? filterTanggalIso, // YYYY-MM-DD
    String? filterIdOperator,
    String? filterIdBarang,
    DateTime? sebelumWaktu,
    int batas = 50,
  });

  /// Memeriksa rantai tanda tangan buku besar stok.
  Future<HasilVerifikasiRantai> verifikasiRantaiBukuBesar();

  /// Membandingkan saldo tersimpan pada data induk dengan jumlah mutasi
  /// buku besar. Selisih menandakan saldo tersimpan pernah diubah di luar
  /// jalur pencatatan.
  Future<List<SelisihStokTercatat>> periksaKonsistensiStok();
}