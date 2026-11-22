import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/domain/entitas/kejadian_stok.dart';
import 'package:saksi_warung/domain/entitas/nota_penjualan.dart';

BarisNota _baris({
  String id = 'b1',
  double kuantitas = 2.0,
  double hargaSatuan = 5000.0,
}) =>
    BarisNota(
      id: id,
      idNota: 'n1',
      idBarang: 'brg',
      namaSatuan: 'Pcs',
      kuantitas: kuantitas,
      hargaSatuan: hargaSatuan,
    );

NotaPenjualan _nota({
  String jenisNota = JenisNota.penjualan,
  double nominalKasbon = 0.0,
  List<BarisNota> baris = const [],
}) =>
    NotaPenjualan(
      id: 'n1',
      jenisNota: jenisNota,
      idOperator: 'op_pemilik',
      metodeBayar: 'TUNAI',
      totalTagihan: 0.0,
      nominalKasbon: nominalKasbon,
      waktuTransaksi: DateTime(2026),
      baris: baris,
    );

void main() {
  group('BarisNota', () {
    test('subtotal adalah kuantitas dikali harga satuan', () {
      expect(_baris(kuantitas: 3, hargaSatuan: 2500).subtotal, 7500.0);
    });

    test('kuantitas negatif menghasilkan subtotal negatif (dokumen koreksi)', () {
      expect(_baris(kuantitas: -3, hargaSatuan: 2500).subtotal, -7500.0);
    });

    test('peta SQL memuat subtotal yang sudah dihitung', () {
      final peta = _baris(hargaSatuan: 4000).kePetaSql();
      expect(peta['subtotal'], 8000.0);
      expect(peta['id_nota'], 'n1');
    });
  });

  group('NotaPenjualan', () {
    test('total kepala dokumen selaras dengan jumlah rincian', () {
      final nota = _nota(baris: [
        _baris(id: 'a', kuantitas: -1, hargaSatuan: 3000),
        _baris(id: 'b', kuantitas: -2, hargaSatuan: 1500),
      ]);
      expect(nota.subtotalBaris, -6000.0);
    });

    test('dokumen penjualan tanpa kasbon dan berisi rincian dapat dikoreksi', () {
      final nota = _nota(baris: [_baris()]);
      expect(nota.dapatDikoreksi, isTrue);
    });

    test('dokumen kasbon tidak dapat dikoreksi karena menyangkut piutang', () {
      final nota = _nota(nominalKasbon: 1000, baris: [_baris()]);
      expect(nota.dapatDikoreksi, isFalse);
    });

    test('dokumen koreksi tidak dapat dikoreksi ulang', () {
      final nota = _nota(jenisNota: JenisNota.koreksi, baris: [_baris()]);
      expect(nota.dapatDikoreksi, isFalse);
    });

    test('dokumen tanpa rincian tidak dapat dikoreksi', () {
      expect(_nota().dapatDikoreksi, isFalse);
    });
  });

  group('JenisNota', () {
    test('hanya dokumen penjualan yang mengurangi persediaan', () {
      expect(JenisNota.mengurangiPersediaan(JenisNota.penjualan), isTrue);
      expect(JenisNota.mengurangiPersediaan(JenisNota.koreksi), isFalse);
      expect(JenisNota.mengurangiPersediaan(JenisNota.retur), isFalse);
    });

    test('tiga jenis dokumen terdaftar', () {
      expect(JenisNota.semua.length, 3);
    });
  });

  group('KejadianStok', () {
    KejadianStok kejadian(String jenis, {double delta = 1.0}) => KejadianStok(
      id: 'k',
      idBarang: 'brg',
      idOperator: 'op',
      jenisKejadian: jenis,
      deltaSatuanDasar: delta,
      waktuKejadian: DateTime(2026),
    );

    test('retur dan koreksi menambah persediaan', () {
      expect(kejadian(JenisKejadianStok.returMasuk).adalahPenambah, isTrue);
      expect(kejadian(JenisKejadianStok.koreksiPenjualan).adalahPenambah, isTrue);
      expect(kejadian(JenisKejadianStok.kulakanMasuk).adalahPenambah, isTrue);
    });

    test('penjualan dan konsumsi pribadi mengurangi persediaan', () {
      expect(kejadian(JenisKejadianStok.penjualanKeluar, delta: -1).adalahPengurang, isTrue);
      expect(kejadian(JenisKejadianStok.konsumsiPribadi, delta: -1).adalahPengurang, isTrue);
    });

    test('retur dan koreksi bukan anomali', () {
      expect(kejadian(JenisKejadianStok.returMasuk).adalahAnomali, isFalse);
      expect(kejadian(JenisKejadianStok.koreksiPenjualan).adalahAnomali, isFalse);
    });

    test('selisih opname dan stok minus tetap dianggap anomali', () {
      expect(kejadian(JenisKejadianStok.selisihOpname).adalahAnomali, isTrue);
      expect(kejadian(JenisKejadianStok.anomaliStokMinus).adalahAnomali, isTrue);
    });
  });
}
