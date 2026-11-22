import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../basis_data/pengelola_basis_data.dart';

/// Cadangan terenkripsi dengan kunci acak per instalasi.
///
/// Kunci tidak diminta dari ingatan pengguna. Kunci dibuat acak, disimpan pada
/// penyimpanan aman perangkat, dan dapat dicetak sebagai kode pemulihan.
/// Dengan begitu memindahkan data ke perangkat lain tidak bergantung pada
/// hafalan, dan tidak ada frasa sandi bawaan yang sama di semua pemasangan.
class LayananCadanganLokal {
  static const _penyimpananAman = FlutterSecureStorage();
  static const _kunciRahasia = 'saksi_warung_kunci_cadangan_v2';

  static const String _magic = 'SWBK';
  static const int _versi = 1;
  static const int _panjangHeader = 4 + 1 + 32 + 16;

  Future<List<int>> _ambilAtauBuatKunci() async {
    final tersimpan = await _penyimpananAman.read(key: _kunciRahasia);
    if (tersimpan != null && tersimpan.isNotEmpty) {
      return kunciDariKode(tersimpan);
    }

    final acak = Random.secure();
    final kunci = List<int>.generate(32, (_) => acak.nextInt(256));
    await _penyimpananAman.write(key: _kunciRahasia, value: kodeDariKunci(kunci));
    return kunci;
  }

  /// Kode pemulihan untuk dicetak atau disalin. Bukan rahasia yang harus
  /// dihafal: cukup disimpan bersama berkas warung.
  Future<String> kodePemulihan() async {
    final kunci = await _ambilAtauBuatKunci();
    return kodeDariKunci(kunci);
  }

  static String kodeDariKunci(List<int> kunci) {
    final hex = kunci
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    final kelompok = <String>[];
    for (var i = 0; i < hex.length; i += 8) {
      kelompok.add(hex.substring(i, min(i + 8, hex.length)));
    }
    return kelompok.join('-');
  }

  static List<int> kunciDariKode(String kode) {
    final bersih = kode.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (bersih.length != 64) {
      throw const FormatException('Kode pemulihan harus 64 digit heksadesimal.');
    }
    return List<int>.generate(
      32,
      (i) => int.parse(bersih.substring(i * 2, i * 2 + 2), radix: 16),
    );
  }

  static enc.Key _kunciAes(List<int> kunci) =>
      enc.Key(Uint8List.fromList(sha256.convert(kunci).bytes));

  Future<({bool berhasil, String pesan, String? jalurHasil})>
  eksporCadanganTerenkripsi({
    String? direktoriTujuan,
    String? kodePemulihanKustom,
  }) async {
    try {
      final jalurDb = PengelolaBasisData.instansi.jalurBerkasAktif;
      final berkasDb = File(jalurDb);
      if (!await berkasDb.exists()) {
        return (berhasil: false, pesan: 'Berkas basis data tidak ditemukan.', jalurHasil: null);
      }

      final kunci = kodePemulihanKustom != null && kodePemulihanKustom.trim().isNotEmpty
          ? kunciDariKode(kodePemulihanKustom)
          : await _ambilAtauBuatKunci();

      final dataMentah = await berkasDb.readAsBytes();
      final sidik = sha256.convert(dataMentah).bytes;
      final iv = enc.IV.fromSecureRandom(16);
      final pengenkripsi = enc.Encrypter(enc.AES(_kunciAes(kunci), mode: enc.AESMode.cbc));
      final terenkripsi = pengenkripsi.encryptBytes(dataMentah, iv: iv);

      final muatan = BytesBuilder()
        ..add(utf8.encode(_magic))
        ..addByte(_versi)
        ..add(sidik)
        ..add(iv.bytes)
        ..add(terenkripsi.bytes);

      final folderTarget = direktoriTujuan != null
          ? Directory(direktoriTujuan)
          : await getApplicationDocumentsDirectory();
      if (!await folderTarget.exists()) {
        await folderTarget.create(recursive: true);
      }

      final capWaktu = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      final berkasTujuan = File(p.join(folderTarget.path, 'saksi_warung_$capWaktu.enc'));
      await berkasTujuan.writeAsBytes(muatan.takeBytes(), flush: true);

      return (berhasil: true, pesan: 'Cadangan terenkripsi berhasil disimpan.', jalurHasil: berkasTujuan.path);
    } catch (e) {
      return (berhasil: false, pesan: 'Gagal membuat cadangan: $e', jalurHasil: null);
    }
  }

  Future<({bool berhasil, String pesan})> imporCadanganTerenkripsi({
    required String jalurBerkasEnc,
    String? kodePemulihan,
  }) async {
    final berkasSumber = File(jalurBerkasEnc);
    if (!await berkasSumber.exists()) {
      return (berhasil: false, pesan: 'Berkas cadangan tidak ditemukan.');
    }

    final jalurDbAktif = PengelolaBasisData.instansi.jalurBerkasAktif;
    final berkasDbAktif = File(jalurDbAktif);
    final berkasPengaman = File('$jalurDbAktif.pengaman');

    try {
      final seluruh = await berkasSumber.readAsBytes();
      if (seluruh.length <= _panjangHeader) {
        return (berhasil: false, pesan: 'Struktur berkas cadangan korup.');
      }

      final magic = utf8.decode(seluruh.sublist(0, 4));
      if (magic != _magic) {
        return (berhasil: false, pesan: 'Berkas ini bukan cadangan Saksi Warung.');
      }
      final versi = seluruh[4];
      if (versi != _versi) {
        return (berhasil: false, pesan: 'Versi berkas cadangan ($versi) tidak dikenali.');
      }

      final sidikTersimpan = seluruh.sublist(5, 37);
      final iv = enc.IV(Uint8List.fromList(seluruh.sublist(37, 53)));
      final cipher = Uint8List.fromList(seluruh.sublist(53));

      final kunci = kodePemulihan != null && kodePemulihan.trim().isNotEmpty
          ? kunciDariKode(kodePemulihan)
          : await _ambilAtauBuatKunci();

      final pengenkripsi = enc.Encrypter(enc.AES(_kunciAes(kunci), mode: enc.AESMode.cbc));
      final dataMentah = pengenkripsi.decryptBytes(enc.Encrypted(cipher), iv: iv);

      final sidikHitung = sha256.convert(dataMentah).bytes;
      for (var i = 0; i < sidikTersimpan.length; i++) {
        if (sidikTersimpan[i] != sidikHitung[i]) {
          return (berhasil: false, pesan: 'Sidik berkas cadangan tidak cocok. Pemulihan dibatalkan.');
        }
      }

      // Baru setelah berkas terbukti utuh, basis data aktif disentuh.
      if (await berkasDbAktif.exists()) {
        await berkasDbAktif.copy(berkasPengaman.path);
      }

      await PengelolaBasisData.instansi.tutupBasisData();
      await berkasDbAktif.writeAsBytes(dataMentah, flush: true);
      await PengelolaBasisData.instansi.inisialisasi();

      final db = await PengelolaBasisData.instansi.basisData;
      await db.rawQuery('SELECT COUNT(*) FROM master_barang');

      if (await berkasPengaman.exists()) {
        await berkasPengaman.delete();
      }

      return (berhasil: true, pesan: 'Pemulihan data berhasil.');
    } catch (e) {
      try {
        await PengelolaBasisData.instansi.tutupBasisData();
        if (await berkasPengaman.exists()) {
          await berkasPengaman.copy(jalurDbAktif);
        }
        await PengelolaBasisData.instansi.inisialisasi();
      } catch (_) {} finally {
        if (await berkasPengaman.exists()) {
          await berkasPengaman.delete();
        }
      }
      return (berhasil: false, pesan: 'Pemulihan gagal (kode salah atau berkas rusak). Data awal dipertahankan.');
    }
  }
}
