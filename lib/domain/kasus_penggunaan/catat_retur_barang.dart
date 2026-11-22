import 'package:uuid/uuid.dart';
import '../entitas/kejadian_stok.dart';
import '../entitas/nota_penjualan.dart';
import '../entitas/satuan_barang.dart';
import '../repositori/kontrak_repositori_inventaris.dart';
import '../repositori/kontrak_repositori_transaksi.dart';

class HasilRetur {
  final bool berhasil;
  final String pesan;
  final String? idNotaRetur;

  const HasilRetur({
    required this.berhasil,
    required this.pesan,
    this.idNotaRetur,
  });
}

/// Mencatat barang yang dikembalikan pembeli.
///
/// Berbeda dengan koreksi dokumen, retur tidak harus mengacu dokumen penjualan
/// tertentu dan boleh sebagian. Dokumen retur bernilai negatif, dan persediaan
/// bertambah melalui kejadian [JenisKejadianStok.returMasuk].
class CatatReturBarang {
  final KontrakRepositoriInventaris _repoInventaris;
  final KontrakRepositoriTransaksi _repoTransaksi;
  static const _uuid = Uuid();

  CatatReturBarang(this._repoInventaris, this._repoTransaksi);

  Future<HasilRetur> jalankan({
    required String idBarang,
    required String namaSatuan,
    required double kuantitas,
    double? hargaSatuan,
    String? catatan,
  }) async {
    if (kuantitas <= 0) {
      return const HasilRetur(berhasil: false, pesan: 'Kuantitas retur harus lebih dari nol.');
    }

    final barang = await _repoInventaris.ambilBarangBerdasarkanId(idBarang);
    if (barang == null) {
      return const HasilRetur(berhasil: false, pesan: 'Barang tidak ditemukan pada data induk.');
    }

    final ({SatuanBarang satuan, double deltaDasar, double total}) rencana;
    try {
      rencana = barang.rencanaPenjualan(
        kuantitas,
        namaSatuan,
        hargaOverride: hargaSatuan,
      );
    } on ArgumentError {
      return HasilRetur(
        berhasil: false,
        pesan: 'Satuan "$namaSatuan" tidak terdaftar untuk ${barang.namaBarang}.',
      );
    }
    final hargaEfektif = hargaSatuan ?? rencana.satuan.hargaJual;
    final pengembalianDasar = rencana.deltaDasar;
    final operator = await _repoTransaksi.ambilOperatorAktif();
    final idNota = _uuid.v4();
    final sekarang = DateTime.now();

    await _repoTransaksi.eksekusiTransaksiAtomik(
      idNota: idNota,
      idOperator: operator.id,
      metodeBayar: 'RETUR',
      totalTagihan: -(kuantitas * hargaEfektif),
      nominalKasbon: 0.0,
      keteranganNota: 'Retur ${barang.namaBarang} (${kuantitas.toStringAsFixed(0)} $namaSatuan)',
      daftarKejadianStok: [
        KejadianStok(
          id: _uuid.v4(),
          idBarang: barang.id,
          idOperator: operator.id,
          jenisKejadian: JenisKejadianStok.returMasuk,
          deltaSatuanDasar: pengembalianDasar,
          hppSaatKejadian: barang.hppTerakhir,
          idReferensi: idNota,
          catatan: catatan ??
              'Retur pembeli: ${kuantitas.toStringAsFixed(0)} $namaSatuan kembali ke rak',
          waktuKejadian: sekarang,
        ),
      ],
      daftarBarisNota: [
        BarisNota(
          id: _uuid.v4(),
          idNota: idNota,
          idBarang: barang.id,
          namaSatuan: namaSatuan,
          kuantitas: -kuantitas,
          hargaSatuan: hargaEfektif,
        ),
      ],
      jenisNota: JenisNota.retur,
    );

    return HasilRetur(
      berhasil: true,
      pesan: 'Retur dicatat. Persediaan bertambah dan dokumen retur tersimpan.',
      idNotaRetur: idNota,
    );
  }
}
