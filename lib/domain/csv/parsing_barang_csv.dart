/// Barang yang dibaca dari satu baris CSV.
class BarisBarangCsv {
  final int nomorBaris;
  final String nama;
  final String kategori;
  final String jenisBarang;
  final String satuanDasar;
  final double hargaJual;
  final double? hpp;
  final double batasMinimum;
  final String? satuanGrosir;
  final double? rasioGrosir;
  final double? hargaGrosir;

  const BarisBarangCsv({
    required this.nomorBaris,
    required this.nama,
    required this.kategori,
    required this.jenisBarang,
    required this.satuanDasar,
    required this.hargaJual,
    this.hpp,
    required this.batasMinimum,
    this.satuanGrosir,
    this.rasioGrosir,
    this.hargaGrosir,
  });
}

class HasilParsingCsv {
  final List<BarisBarangCsv> baris;
  final List<String> galat;

  const HasilParsingCsv({required this.baris, required this.galat});

  bool get adaGalat => galat.isNotEmpty;
}

/// Pembaca CSV sederhana untuk memasukkan banyak barang sekaligus.
///
/// Format (dipisah titik koma):
/// `nama ; kategori ; jenis ; satuan dasar ; harga jual ; hpp ; batas minimum ;
///  satuan grosir ; isi per grosir ; harga grosir`
///
/// Kolom grosir dan HPP boleh dikosongkan. Baris kosong dan baris berawalan `#`
/// dilewati. Koma pada angka diterima sebagai pemisah desimal.
abstract final class ParsingBarangCsv {
  static HasilParsingCsv urai(String teks) {
    final baris = <BarisBarangCsv>[];
    final galat = <String>[];

    final daftarBaris = teks.split('\n');
    for (var i = 0; i < daftarBaris.length; i++) {
      final mentah = daftarBaris[i].trim();
      if (mentah.isEmpty || mentah.startsWith('#')) continue;

      final kolom = mentah.split(';').map((k) => k.trim()).toList();
      final nomorBaris = i + 1;

      if (kolom.length < 7) {
        galat.add('Baris $nomorBaris: butuh minimal 7 kolom, ditemukan ${kolom.length}.');
        continue;
      }

      double? angka(String nilai) {
        final bersih = nilai.replaceAll(',', '.').trim();
        if (bersih.isEmpty) return null;
        return double.tryParse(bersih);
      }

      final nama = kolom[0];
      final satuanDasar = kolom[3];
      final hargaJual = angka(kolom[4]);
      final hpp = angka(kolom[5]);
      final batas = angka(kolom[6]);

      if (nama.isEmpty) {
        galat.add('Baris $nomorBaris: nama barang kosong.');
        continue;
      }
      if (satuanDasar.isEmpty) {
        galat.add('Baris $nomorBaris: satuan dasar kosong.');
        continue;
      }
      if (hargaJual == null || hargaJual < 0) {
        galat.add('Baris $nomorBaris: harga jual tidak sah.');
        continue;
      }
      if (batas == null || batas <= 0) {
        galat.add('Baris $nomorBaris: batas stok minimum harus lebih dari nol.');
        continue;
      }

      final jenis = kolom[2].toUpperCase() == 'CURAH' ? 'CURAH' : 'KEMASAN';
      final satuanGrosir = kolom.length > 7 && kolom[7].isNotEmpty ? kolom[7] : null;
      final rasioGrosir = kolom.length > 8 ? angka(kolom[8]) : null;
      final hargaGrosir = kolom.length > 9 ? angka(kolom[9]) : null;

      if (satuanGrosir != null) {
        if (rasioGrosir == null || rasioGrosir <= 1) {
          galat.add('Baris $nomorBaris: isi per satuan grosir harus lebih dari 1.');
          continue;
        }
        if (hargaGrosir == null || hargaGrosir < 0) {
          galat.add('Baris $nomorBaris: harga jual grosir tidak sah.');
          continue;
        }
      }

      baris.add(
        BarisBarangCsv(
          nomorBaris: nomorBaris,
          nama: nama,
          kategori: kolom[1].isEmpty ? 'Umum' : kolom[1],
          jenisBarang: jenis,
          satuanDasar: satuanDasar,
          hargaJual: hargaJual,
          hpp: hpp,
          batasMinimum: batas,
          satuanGrosir: satuanGrosir,
          rasioGrosir: rasioGrosir,
          hargaGrosir: hargaGrosir,
        ),
      );
    }

    return HasilParsingCsv(baris: baris, galat: galat);
  }
}
