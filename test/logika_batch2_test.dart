import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/domain/entitas/barang.dart';
import 'package:saksi_warung/domain/entitas/hasil_peringkat_spk.dart';
import 'package:saksi_warung/domain/entitas/satuan_barang.dart';
import 'package:saksi_warung/domain/spk/kalkulator_bobot_ahp.dart';
import 'package:saksi_warung/domain/spk/mesin_peringkat_topsis.dart';

List<SatuanBarang> _satuan(List<(String, double, double)> data) => data
    .map((d) => SatuanBarang(
          id: d.$1,
          idBarang: 'b',
          namaSatuan: d.$1,
          rasioKeDasar: d.$2,
          hargaJual: d.$3,
        ))
    .toList();

void main() {
  group('konversi satuan', () {
    test('barang curah memakai rasio, bukan asumsi kg = 1000', () {
      // Satuan dasar Kg, satuan Kg berasio 1. Kode lama mengalikan 1000
      // hanya karena namanya "kg".
      final barang = BarangCurah(
        id: 'b',
        namaBarang: 'Gula',
        kategori: 'Sembako',
        satuanDasar: 'Kg',
        batasStokMinimum: 1,
        daftarSatuan: _satuan([('Kg', 1.0, 15000.0), ('Ons', 0.1, 2000.0)]),
      );

      expect(barang.hitungPenguranganDasar(2, 'Kg'), 2.0);
      expect(barang.hitungPenguranganDasar(5, 'Ons'), closeTo(0.5, 1e-9));
    });

    test('barang curah dengan satuan dasar gram tetap memakai rasio', () {
      final barang = BarangCurah(
        id: 'b',
        namaBarang: 'Beras',
        kategori: 'Sembako',
        satuanDasar: 'Gram',
        batasStokMinimum: 5000,
        daftarSatuan: _satuan([('Gram', 1.0, 15.0), ('Kg', 1000.0, 15000.0)]),
      );

      expect(barang.hitungPenguranganDasar(1, 'Kg'), 1000.0);
      expect(barang.hitungPenguranganDasar(250, 'Gram'), 250.0);
    });

    test('harga total memakai harga satuan terdaftar', () {
      final barang = BarangKemasan(
        id: 'b',
        namaBarang: 'Kopi',
        kategori: 'Minuman',
        satuanDasar: 'Pcs',
        batasStokMinimum: 5,
        daftarSatuan: _satuan([('Pcs', 1.0, 1500.0), ('Renceng', 10.0, 14000.0)]),
      );

      expect(barang.hitungTotalHarga(3, 'Pcs'), 4500.0);
      expect(barang.hitungTotalHarga(2, 'Renceng'), 28000.0);
      expect(barang.hitungTotalHarga(1, 'Pcs', hargaOverride: 2000), 2000.0);
    });
  });

  group('pencarian satuan', () {
    final barang = BarangKemasan(
      id: 'b',
      namaBarang: 'Kopi',
      kategori: 'Minuman',
      satuanDasar: 'Pcs',
      batasStokMinimum: 5,
      daftarSatuan: _satuan([('Pcs', 1.0, 1500.0)]),
    );

    test('satuan terdaftar ditemukan tanpa peduli huruf besar-kecil', () {
      expect(barang.cariSatuan('pcs').namaSatuan, 'Pcs');
      expect(barang.cariSatuanOpsional('PCS'), isNotNull);
    });

    test('satuan tidak dikenal menjadi null pada pencarian opsional', () {
      expect(barang.cariSatuanOpsional('Dus'), isNull);
    });

    test('satuan tidak dikenal ditolak keras, tidak diganti harga nol', () {
      expect(() => barang.cariSatuan('Dus'), throwsArgumentError);
    });

    test('barang tanpa satuan ditandai', () {
      final kosong = const BarangKemasan(
        id: 'x',
        namaBarang: 'Tanpa Satuan',
        kategori: 'Umum',
        satuanDasar: 'Pcs',
        batasStokMinimum: 1,
      );
      expect(kosong.punyaSatuan, isFalse);
      expect(kosong.cariSatuanOpsional('Pcs'), isNull);
    });
  });

  group('AHP', () {
    final kalkulator = KalkulatorBobotAhp();

    test('matriks bawaan konsisten', () {
      final hasil = kalkulator.hitungBobot(KalkulatorBobotAhp.matriksBawaan());
      expect(hasil.konsisten, isTrue);
      expect(hasil.consistencyRatio, lessThan(KalkulatorBobotAhp.batasKonsisten));
    });

    test('rasio konsistensi dilaporkan apa adanya tanpa pembatasan', () {
      final tidakKonsisten = [
        [1.0, 9.0, 1 / 9, 1 / 9],
        [1 / 9, 1.0, 9.0, 1 / 9],
        [9.0, 1 / 9, 1.0, 9.0],
        [9.0, 9.0, 1 / 9, 1.0],
      ];
      final hasil = kalkulator.hitungBobot(tidakKonsisten);
      // Nilai harus sama dengan CI/RI tanpa di-clamp.
      expect(
        hasil.consistencyRatio,
        closeTo(hasil.consistencyIndex / KalkulatorBobotAhp.randomIndex[3], 1e-9),
      );
      expect(hasil.consistencyRatio, greaterThan(1.0));
      expect(hasil.konsisten, isFalse);
    });

    test('tabel Random Index mencakup sampai sepuluh kriteria', () {
      expect(KalkulatorBobotAhp.ukuranMaksimum, 10);
      expect(KalkulatorBobotAhp.randomIndex[6], 1.32);
      expect(KalkulatorBobotAhp.randomIndex[9], 1.49);
    });

    test('matriks tidak persegi ditolak', () {
      expect(
        () => kalkulator.hitungBobot([
          [1.0, 2.0],
          [0.5],
        ]),
        throwsArgumentError,
      );
    });

    test('sel nol atau negatif ditolak', () {
      expect(
        () => kalkulator.hitungBobot([
          [1.0, 0.0],
          [0.0, 1.0],
        ]),
        throwsArgumentError,
      );
    });

    test('jumlah kriteria melebihi tabel ditolak', () {
      final besar = List.generate(11, (i) => List.generate(11, (j) => i == j ? 1.0 : 2.0));
      expect(() => kalkulator.hitungBobot(besar), throwsArgumentError);
    });

    test('matriksSah menerima bawaan dan menolak yang rusak', () {
      expect(KalkulatorBobotAhp.matriksSah(KalkulatorBobotAhp.matriksBawaan()), isTrue);
      expect(KalkulatorBobotAhp.matriksSah([[1.0, double.nan], [1.0, 1.0]]), isFalse);
      expect(KalkulatorBobotAhp.matriksSah([]), isFalse);
    });
  });

  group('TOPSIS', () {
    MetrikKandidatKulakan kandidat({
      required String id,
      required int anomali,
      double keluar = 0,
    }) =>
        MetrikKandidatKulakan(
          idBarang: id,
          namaBarang: id,
          satuanDasar: 'Pcs',
          stokTercatatDasar: 10,
          batasStokMinimum: 5,
          kecepatanKeluar7Hari: keluar,
          frekuensiAnomali: anomali,
        );

    test('arah kriteria anomali dinyatakan eksplisit', () {
      expect(MesinPeringkatTopsis.anomaliSebagaiKriteriaBenefit, isTrue);
      expect(MesinPeringkatTopsis.nilaiKriteriaAnomali(3), 3.0);
      expect(MesinPeringkatTopsis.nilaiKriteriaAnomali(-2), 0.0);
    });

    test('dengan arah benefit, anomali lebih sering berperingkat lebih tinggi', () {
      final hasil = MesinPeringkatTopsis().hitungPeringkat(
        [
          kandidat(id: 'jarang', anomali: 0),
          kandidat(id: 'sering', anomali: 5),
        ],
        [0.25, 0.25, 0.25, 0.25],
      );

      expect(hasil.first.idBarang, 'sering');
      expect(hasil.last.idBarang, 'jarang');
    });

    test('skor preferensi berada pada rentang nol sampai satu', () {
      final hasil = MesinPeringkatTopsis().hitungPeringkat(
        [kandidat(id: 'a', anomali: 1, keluar: 4), kandidat(id: 'b', anomali: 2)],
        [0.4, 0.3, 0.2, 0.1],
      );
      for (final item in hasil) {
        expect(item.skorPreferensiTopsis, inInclusiveRange(0.0, 1.0));
      }
    });
  });

  group('rencanaPenjualan', () {
    final barang = BarangKemasan(
      id: 'b',
      namaBarang: 'Kopi',
      kategori: 'Minuman',
      satuanDasar: 'Pcs',
      batasStokMinimum: 5,
      daftarSatuan: _satuan([('Pcs', 1.0, 1500.0), ('Renceng', 10.0, 14000.0)]),
    );

    test('delta persediaan dan nilai uang diturunkan dari satuan yang sama', () {
      final rencana = barang.rencanaPenjualan(2, 'Renceng');
      expect(rencana.satuan.namaSatuan, 'Renceng');
      expect(rencana.deltaDasar, 20.0);
      expect(rencana.total, 28000.0);
    });

    test('harga override dipakai untuk nilai uang, bukan untuk konversi', () {
      final rencana = barang.rencanaPenjualan(2, 'Pcs', hargaOverride: 1000);
      expect(rencana.deltaDasar, 2.0);
      expect(rencana.total, 2000.0);
    });

    test('satuan tak terdaftar ditolak sebelum ada perhitungan', () {
      expect(() => barang.rencanaPenjualan(1, 'Dus'), throwsArgumentError);
    });
  });
}
