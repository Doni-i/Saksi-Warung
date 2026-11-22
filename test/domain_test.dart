import 'package:flutter_test/flutter_test.dart';
import 'package:saksi_warung/domain/entitas/makro_transaksi.dart';
import 'package:saksi_warung/domain/spk/kalkulator_bobot_ahp.dart';
import 'package:saksi_warung/inti/keamanan/pengelola_kunci_audit.dart';

void main() {
  test('AHP default matrix is consistent (CR < 0.10)', () {
    final ahp = KalkulatorBobotAhp();
    final hasil = ahp.hitungBobot(KalkulatorBobotAhp.matriksBawaan());
    expect(hasil.konsisten, isTrue);
  });

  test('MakroTransaksi computes fractional measurement totals accurately', () {
    const makro = MakroTransaksi(
      id: 'mkr_beras_setengah',
      labelTombol: 'Beras Medium (0.5 Kg)',
      idBarang: 'brg_beras_medium',
      namaSatuan: 'Kg',
      kuantitasBawaan: 0.5,
      hargaSatuanBawaan: 15000.0,
    );
    expect(makro.totalNominalBawaan, 7500.0);
    final diubah = makro.copyWith(kuantitasBawaan: 0.25);
    expect(diubah.totalNominalBawaan, 3750.0);
  });

  test('PIN diturunkan deterministik dengan salt yang sama', () {
    final salt = PengelolaKunciAudit.buatSalt();
    expect(
      PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt),
      equals(PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt)),
    );
    expect(
      PengelolaKunciAudit.turunkanPin('1234', saltBase64: salt),
      isNot(equals(PengelolaKunciAudit.turunkanPin('4321', saltBase64: salt))),
    );
  });

  test('salt berbeda menghasilkan turunan berbeda untuk PIN sama', () {
    final saltA = PengelolaKunciAudit.buatSalt();
    final saltB = PengelolaKunciAudit.buatSalt();
    expect(saltA, isNot(equals(saltB)));
    expect(
      PengelolaKunciAudit.turunkanPin('1234', saltBase64: saltA),
      isNot(equals(PengelolaKunciAudit.turunkanPin('1234', saltBase64: saltB))),
    );
  });
}