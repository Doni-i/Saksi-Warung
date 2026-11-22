import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../domain/csv/parsing_barang_csv.dart';
import '../../domain/entitas/arus_persediaan.dart';
import '../../domain/entitas/barang.dart';
import '../../domain/entitas/kejadian_stok.dart';
import '../../domain/entitas/satuan_barang.dart';
import '../../domain/kasus_penggunaan/catat_retur_barang.dart';
import '../../domain/kasus_penggunaan/catat_stok_masuk.dart';
import '../../domain/kasus_penggunaan/rekonsiliasi_stok_opname.dart';
import '../../domain/repositori/kontrak_repositori_inventaris.dart';

class PengendaliInventaris extends ChangeNotifier {
  final KontrakRepositoriInventaris _repoInventaris;
  final CatatStokMasuk _catatStokMasuk;
  final RekonsiliasiStokOpname _rekonsiliasiOpname;
  final CatatReturBarang _catatRetur;
  static const _uuid = Uuid();

  PengendaliInventaris(
      this._repoInventaris,
      this._catatStokMasuk,
      this._rekonsiliasiOpname,
      this._catatRetur,
      );

  List<Barang> daftarBarang = [];
  List<KejadianStok> daftarAnomali = [];
  List<ArusPersediaanBarang> arusPersediaan = [];
  int rentangArusHari = 7;
  bool sedangMemuat = true;

  Future<void> muatUlangInventaris() async {
    sedangMemuat = true;
    notifyListeners();

    daftarBarang = await _repoInventaris.ambilSemuaBarangAktif();
    daftarAnomali = await _repoInventaris.ambilDaftarAnomaliTerbaru();

    sedangMemuat = false;
    notifyListeners();
  }

  List<SatuanBarang> _susunDaftarSatuan({
    required String idBarang,
    required String satuanDasar,
    required double hargaJualDasar,
    String? idSatuanDasarLama,
    String? namaSatuanGrosir,
    double? rasioSatuanGrosir,
    double? hargaJualGrosir,
    String? idSatuanGrosirLama,
  }) {
    final daftarSatuan = <SatuanBarang>[
      SatuanBarang(
        id: idSatuanDasarLama ?? _uuid.v4(),
        idBarang: idBarang,
        namaSatuan: satuanDasar,
        rasioKeDasar: 1.0,
        hargaJual: hargaJualDasar,
      ),
    ];

    if (namaSatuanGrosir != null &&
        namaSatuanGrosir.trim().isNotEmpty &&
        rasioSatuanGrosir != null &&
        rasioSatuanGrosir > 1 &&
        hargaJualGrosir != null) {
      daftarSatuan.add(
        SatuanBarang(
          id: idSatuanGrosirLama ?? _uuid.v4(),
          idBarang: idBarang,
          namaSatuan: namaSatuanGrosir.trim(),
          rasioKeDasar: rasioSatuanGrosir,
          hargaJual: hargaJualGrosir,
        ),
      );
    }

    return daftarSatuan;
  }

  Future<({bool berhasil, String pesan})> tambahBarangMaster({
    String? kodeSku,
    required String namaBarang,
    required String kategori,
    required String jenisBarang,
    required String satuanDasar,
    double? hppTerakhir,
    required double batasStokMinimum,
    required double hargaJualDasar,
    String? namaSatuanGrosir,
    double? rasioSatuanGrosir,
    double? hargaJualGrosir,
  }) async {
    final galat = _validasiBatasMinimum(jenisBarang, batasStokMinimum);
    if (galat != null) return (berhasil: false, pesan: galat);

    final idBarang = _uuid.v4();
    final daftarSatuan = _susunDaftarSatuan(
      idBarang: idBarang,
      satuanDasar: satuanDasar,
      hargaJualDasar: hargaJualDasar,
      namaSatuanGrosir: namaSatuanGrosir,
      rasioSatuanGrosir: rasioSatuanGrosir,
      hargaJualGrosir: hargaJualGrosir,
    );

    final Barang entitas = jenisBarang == 'CURAH'
        ? BarangCurah(
      id: idBarang,
      kodeSku: kodeSku,
      namaBarang: namaBarang.trim(),
      kategori: kategori.trim().isEmpty ? 'Umum' : kategori.trim(),
      satuanDasar: satuanDasar,
      hppTerakhir: hppTerakhir,
      batasStokMinimum: batasStokMinimum,
      daftarSatuan: daftarSatuan,
    )
        : BarangKemasan(
      id: idBarang,
      kodeSku: kodeSku,
      namaBarang: namaBarang.trim(),
      kategori: kategori.trim().isEmpty ? 'Umum' : kategori.trim(),
      satuanDasar: satuanDasar,
      hppTerakhir: hppTerakhir,
      batasStokMinimum: batasStokMinimum,
      daftarSatuan: daftarSatuan,
    );

    await _repoInventaris.simpanBarangBaru(entitas, daftarSatuan);
    await muatUlangInventaris();
    return (berhasil: true, pesan: 'Master barang ${namaBarang.trim()} ditambahkan.');
  }

  Future<({bool berhasil, String pesan})> perbaruiBarangMaster({
    required Barang barangLama,
    String? kodeSku,
    required String namaBarang,
    required String kategori,
    required String jenisBarang,
    required String satuanDasar,
    double? hppTerakhir,
    required double batasStokMinimum,
    required double hargaJualDasar,
    String? namaSatuanGrosir,
    double? rasioSatuanGrosir,
    double? hargaJualGrosir,
  }) async {
    final galat = _validasiBatasMinimum(jenisBarang, batasStokMinimum);
    if (galat != null) return (berhasil: false, pesan: galat);

    final satuanDasarLama = barangLama.daftarSatuan
        .where((s) => s.namaSatuan.toLowerCase() == barangLama.satuanDasar.toLowerCase())
        .firstOrNull;
    final satuanGrosirLama = barangLama.daftarSatuan
        .where((s) => s.namaSatuan.toLowerCase() != barangLama.satuanDasar.toLowerCase())
        .firstOrNull;

    final daftarSatuan = _susunDaftarSatuan(
      idBarang: barangLama.id,
      satuanDasar: satuanDasar,
      hargaJualDasar: hargaJualDasar,
      idSatuanDasarLama: satuanDasarLama?.id,
      namaSatuanGrosir: namaSatuanGrosir,
      rasioSatuanGrosir: rasioSatuanGrosir,
      hargaJualGrosir: hargaJualGrosir,
      idSatuanGrosirLama: satuanGrosirLama?.id,
    );

    final Barang entitasBaru = jenisBarang == 'CURAH'
        ? BarangCurah(
      id: barangLama.id,
      kodeSku: kodeSku ?? barangLama.kodeSku,
      namaBarang: namaBarang.trim(),
      kategori: kategori.trim().isEmpty ? 'Umum' : kategori.trim(),
      satuanDasar: satuanDasar,
      hppTerakhir: hppTerakhir,
      batasStokMinimum: batasStokMinimum,
      stokTercatatDasar: barangLama.stokTercatatDasar,
      jumlahAnomaliTercatat: barangLama.jumlahAnomaliTercatat,
      aktif: barangLama.aktif,
      daftarSatuan: daftarSatuan,
    )
        : BarangKemasan(
      id: barangLama.id,
      kodeSku: kodeSku ?? barangLama.kodeSku,
      namaBarang: namaBarang.trim(),
      kategori: kategori.trim().isEmpty ? 'Umum' : kategori.trim(),
      satuanDasar: satuanDasar,
      hppTerakhir: hppTerakhir,
      batasStokMinimum: batasStokMinimum,
      stokTercatatDasar: barangLama.stokTercatatDasar,
      jumlahAnomaliTercatat: barangLama.jumlahAnomaliTercatat,
      aktif: barangLama.aktif,
      daftarSatuan: daftarSatuan,
    );

    await _repoInventaris.perbaruiMasterBarang(entitasBaru, daftarSatuan);
    await muatUlangInventaris();
    return (berhasil: true, pesan: 'Perubahan ${namaBarang.trim()} disimpan.');
  }

  /// Batas stok minimum wajib bermakna. Untuk barang curah nilainya dinyatakan
  /// dalam satuan dasar (misal gram), sehingga tidak boleh memakai angka bawaan
  /// yang kebetulan dipakai barang kemasan.
  static String? _validasiBatasMinimum(String jenisBarang, double batas) {
    if (batas <= 0) {
      return jenisBarang == 'CURAH'
          ? 'Batas stok minimum barang curah wajib diisi dalam satuan dasar dan lebih dari nol.'
          : 'Batas stok minimum wajib diisi dan lebih dari nol.';
    }
    return null;
  }

  Future<void> nonaktifkanBarang(String idBarang) async {
    await _repoInventaris.nonaktifkanBarang(idBarang);
    await muatUlangInventaris();
  }

  Future<({bool berhasil, String pesan})> catatKulakanAtauKonsumsi({
    required String idBarang,
    required String namaSatuan,
    required double kuantitas,
    double? totalHargaKulakan,
    bool konsumsiPribadi = false,
  }) async {
    final hasil = await _catatStokMasuk.jalankan(
      idBarang: idBarang,
      namaSatuan: namaSatuan,
      kuantitasMasuk: kuantitas,
      totalHargaKulakan: totalHargaKulakan,
      konsumsiPribadiKeluar: konsumsiPribadi,
    );
    if (hasil.berhasil) {
      await muatUlangInventaris();
    }
    return hasil;
  }

  Future<HasilRetur> catatRetur({
    required String idBarang,
    required String namaSatuan,
    required double kuantitas,
    double? hargaSatuan,
    String? catatan,
  }) async {
    final hasil = await _catatRetur.jalankan(
      idBarang: idBarang,
      namaSatuan: namaSatuan,
      kuantitas: kuantitas,
      hargaSatuan: hargaSatuan,
      catatan: catatan,
    );
    if (hasil.berhasil) {
      await muatUlangInventaris();
    }
    return hasil;
  }

  Future<({bool berhasil, String pesan, double selisihDasar})> eksekusiOpname({
    required String idBarang,
    required double jumlahFisikDasar,
    String? catatan,
  }) async {
    final hasil = await _rekonsiliasiOpname.jalankan(
      idBarang: idBarang,
      jumlahFisikTerhitungDasar: jumlahFisikDasar,
      catatanOpname: catatan,
    );
    if (hasil.berhasil) {
      await muatUlangInventaris();
    }
    return hasil;
  }

  Future<void> muatArus(int hari) async {
    rentangArusHari = hari;
    arusPersediaan = await _repoInventaris.ambilArusPersediaan(hari: hari);
    notifyListeners();
  }

  /// Memasukkan banyak barang dari teks CSV. Baris yang gagal dilaporkan
  /// satu per satu, dan baris yang sah tetap tersimpan.
  Future<({bool berhasil, String pesan})> imporBarangCsv(String teks) async {
    final hasil = ParsingBarangCsv.urai(teks);
    if (hasil.baris.isEmpty) {
      return (
        berhasil: false,
        pesan: hasil.adaGalat
            ? 'Tidak ada baris sah. ${hasil.galat.first}'
            : 'Tidak ada baris yang dapat dibaca.',
      );
    }

    var berhasil = 0;
    final gagal = <String>[...hasil.galat];

    for (final baris in hasil.baris) {
      final res = await tambahBarangMaster(
        namaBarang: baris.nama,
        kategori: baris.kategori,
        jenisBarang: baris.jenisBarang,
        satuanDasar: baris.satuanDasar,
        hppTerakhir: baris.hpp,
        batasStokMinimum: baris.batasMinimum,
        hargaJualDasar: baris.hargaJual,
        namaSatuanGrosir: baris.satuanGrosir,
        rasioSatuanGrosir: baris.rasioGrosir,
        hargaJualGrosir: baris.hargaGrosir,
      );
      if (res.berhasil) {
        berhasil++;
      } else {
        gagal.add('Baris ${baris.nomorBaris}: ${res.pesan}');
      }
    }

    await muatUlangInventaris();

    return (
      berhasil: berhasil > 0,
      pesan: gagal.isEmpty
          ? '$berhasil barang ditambahkan.'
          : '$berhasil barang ditambahkan, ${gagal.length} baris bermasalah: ${gagal.first}',
    );
  }

  Future<List<KejadianStok>> ambilLogBarang(String idBarang) {
    return _repoInventaris.ambilRiwayatKejadianBarang(idBarang);
  }
}