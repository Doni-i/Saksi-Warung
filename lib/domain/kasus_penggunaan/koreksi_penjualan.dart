import 'package:uuid/uuid.dart';
import '../entitas/kejadian_stok.dart';
import '../entitas/nota_penjualan.dart';
import '../repositori/kontrak_repositori_inventaris.dart';
import '../repositori/kontrak_repositori_transaksi.dart';

class HasilKoreksi {
  final bool berhasil;
  final String pesan;
  final String? idNotaKoreksi;

  const HasilKoreksi({
    required this.berhasil,
    required this.pesan,
    this.idNotaKoreksi,
  });
}

/// Membalik satu dokumen penjualan dengan dokumen koreksi.
///
/// Buku besar stok bersifat mencatat, bukan menimpa: dokumen penjualan asli
/// tidak dihapus. Koreksi menulis dokumen baru yang merujuk dokumen asal,
/// lalu memunculkan kejadian stok masuk sebesar kuantitas yang dijual.
class KoreksiPenjualan {
  final KontrakRepositoriInventaris _repoInventaris;
  final KontrakRepositoriTransaksi _repoTransaksi;
  static const _uuid = Uuid();

  KoreksiPenjualan(this._repoInventaris, this._repoTransaksi);

  Future<HasilKoreksi> jalankan({
    required String idNotaAsal,
    String? catatan,
  }) async {
    final nota = await _repoTransaksi.ambilNota(idNotaAsal);
    if (nota == null) {
      return const HasilKoreksi(berhasil: false, pesan: 'Dokumen penjualan tidak ditemukan.');
    }
    if (nota.jenisNota != JenisNota.penjualan) {
      return const HasilKoreksi(
        berhasil: false,
        pesan: 'Hanya dokumen penjualan yang dapat dikoreksi.',
      );
    }
    if (nota.nominalKasbon > 0) {
      return const HasilKoreksi(
        berhasil: false,
        pesan: 'Dokumen kasbon belum dapat dikoreksi karena menyangkut piutang pelanggan.',
      );
    }
    if (nota.baris.isEmpty) {
      return const HasilKoreksi(
        berhasil: false,
        pesan: 'Dokumen tidak memiliki rincian sehingga tidak dapat dikoreksi.',
      );
    }

    final operator = await _repoTransaksi.ambilOperatorAktif();
    final idNotaBaru = _uuid.v4();
    final sekarang = DateTime.now();

    final daftarBaris = <BarisNota>[];
    final daftarKejadian = <KejadianStok>[];
    var totalKoreksi = 0.0;

    for (final asal in nota.baris) {
      final barang = await _repoInventaris.ambilBarangBerdasarkanId(asal.idBarang);
      if (barang == null) {
        return HasilKoreksi(
          berhasil: false,
          pesan: 'Barang pada dokumen asal tidak lagi tersedia (${asal.idBarang}).',
        );
      }

      final kuantitasAsli = asal.kuantitas.abs();
      final double pengembalianDasar;
      try {
        pengembalianDasar =
            barang.hitungPenguranganDasar(kuantitasAsli, asal.namaSatuan);
      } on ArgumentError {
        return HasilKoreksi(
          berhasil: false,
          pesan: 'Satuan "${asal.namaSatuan}" tidak lagi terdaftar untuk ${barang.namaBarang}.',
        );
      }
      totalKoreksi -= kuantitasAsli * asal.hargaSatuan;

      daftarBaris.add(
        BarisNota(
          id: _uuid.v4(),
          idNota: idNotaBaru,
          idBarang: asal.idBarang,
          namaSatuan: asal.namaSatuan,
          kuantitas: -kuantitasAsli,
          hargaSatuan: asal.hargaSatuan,
        ),
      );

      daftarKejadian.add(
        KejadianStok(
          id: _uuid.v4(),
          idBarang: asal.idBarang,
          idOperator: operator.id,
          jenisKejadian: JenisKejadianStok.koreksiPenjualan,
          deltaSatuanDasar: pengembalianDasar,
          hppSaatKejadian: barang.hppTerakhir,
          idReferensi: idNotaBaru,
          catatan: catatan ??
              'KOREKSI dokumen ${nota.id}: ${kuantitasAsli.toStringAsFixed(0)} ${asal.namaSatuan} dikembalikan ke persediaan',
          waktuKejadian: sekarang,
        ),
      );
    }

    await _repoTransaksi.eksekusiTransaksiAtomik(
      idNota: idNotaBaru,
      idOperator: operator.id,
      metodeBayar: 'KOREKSI',
      totalTagihan: totalKoreksi,
      nominalKasbon: 0.0,
      keteranganNota: 'Koreksi atas dokumen ${nota.id}',
      daftarKejadianStok: daftarKejadian,
      daftarBarisNota: daftarBaris,
      jenisNota: JenisNota.koreksi,
      idNotaAsal: nota.id,
    );

    return HasilKoreksi(
      berhasil: true,
      pesan: 'Penjualan dibatalkan melalui dokumen koreksi. Persediaan dikembalikan.',
      idNotaKoreksi: idNotaBaru,
    );
  }
}
