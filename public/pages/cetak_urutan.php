<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_login();

$bobot = ringkasan_bobot($conn);
$data = hitung_saw($conn);
$siap = $bobot['valid'] && $data['lengkap'] && !empty($data['alternatif']);
$sesi = $conn->query('SELECT MAX(tanggal_hitung) AS tanggal FROM hasil')->fetch_assoc();
?>
<!doctype html>
<html lang="id" data-bs-theme="light">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Lembar Urutan Belanja</title>
    <link rel="icon" href="<?= e($BASE_URL) ?>/favicon.svg" type="image/svg+xml">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/bootstrap.min.css">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/app.css?v=<?= e(CSS_V) ?>">
    <style>
        body { background: #fff; color: #000; }
        .lembar { max-width: 800px; margin: 0 auto; padding: 24px; }
        .kop { border-bottom: 2px solid #0f172a; padding-bottom: 6px; margin-bottom: 8px; display: flex; gap: 12px; align-items: flex-start; }
        .kop-judul { font-size: 14px; font-weight: 600; letter-spacing: -0.01em; }
        .kop-sub { font-size: 10.5px; color: #475569; }
        .tbl tbody td { padding: 3px 10px; font-size: 10px; line-height: 1.3; }
        .tbl thead th { font-size: 8.5px; color: #475569; padding: 0 10px 4px; }
        .kolom-tick { width: 30px; }
        .tick { width: 12px; height: 12px; border: 1px solid #64748b; border-radius: 3px; display: inline-block; }
        .tanda { margin-top: 10px; display: flex; justify-content: flex-end; }
        .tanda div { text-align: center; font-size: 10.5px; }
        .tanda .garis { border-top: 1px solid #0f172a; width: 180px; margin: 26px auto 0; padding-top: 3px; }
        @media print {
            .no-print { display: none !important; }
            @page { size: A4; margin: 0; }
            .lembar { max-width: none; padding: 12mm 14mm; }
        }
    </style>
</head>
<body>
<div class="lembar">
    <div class="d-flex justify-content-end gap-2 mb-3 no-print">
        <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/index.php">Kembali</a>
        <button class="btn btn-primary btn-sm" onclick="window.print()">Cetak</button>
    </div>

    <?php if (!$siap): ?>
        <div class="notice notice-warn">Urutan belum bisa dicetak karena bobot atau isian kondisi rak belum lengkap.</div>
    <?php else: ?>
        <div class="kop">
            <span class="brand-mark" style="width:32px;height:32px;font-size:12px">SW</span>
            <div style="flex:1">
                <div class="kop-judul"><?= e(APP_NAME) ?></div>
                <div class="kop-sub">Urutan prioritas belanja barang</div>
            </div>
            <div class="kop-sub" style="text-align:right">
                Dicetak <?= e(date('d-m-Y H:i')) ?><br>
                <?= $sesi && $sesi['tanggal'] ? 'Arsip terakhir ' . e(date('d-m-Y H:i', strtotime($sesi['tanggal']))) : 'Belum ada arsip' ?>
            </div>
        </div>

        <div style="font-size:12px;font-weight:600;margin:2px 0 0">Lembar Urutan Belanja</div>
        <div class="kop-sub" style="margin-bottom:10px">Daftar barang yang perlu dibeli lebih dahulu, sesuai peringkat hasil perhitungan</div>

        <table class="tbl" style="width:100%">
            <thead>
            <tr>
                <th class="kolom-tick" style="font-size:9px">Beli</th>
                <th style="width:52px">No</th>
                <th>Barang</th>
                <th style="width:120px">Satuan</th>
                <th class="num" style="width:74px">Nilai</th>
            </tr>
            </thead>
            <tbody>
            <?php foreach ($data['urut'] as $alt): $ida = (int) $alt['id_alternatif']; ?>
                <tr>
                    <td><span class="tick"></span></td>
                    <td><?= (int) $data['peringkat'][$ida] ?></td>
                    <td>
                        <?= e($alt['nama_barang']) ?>
                        <div style="font-size:10.5px;color:#64748b">
                            <?php $alasan = label_alasan($data, $ida); $potong = [];
                            foreach ($data['kriteria'] as $kri) { $kode = (string) $kri['kode_kriteria'];
                                if (isset($alasan[$kode])) { $potong[] = $kri['nama_kriteria'] . ': ' . $alasan[$kode]['label']; } }
                            echo e(implode(' | ', $potong)); ?>
                        </div>
                    </td>
                    <td><?= e($alt['satuan']) ?></td>
                    <td class="num"><?= format_angka($data['preferensi'][$ida]) ?></td>
                </tr>
            <?php endforeach; ?>
            </tbody>
        </table>

        <p style="font-size:9.5px;color:#475569;margin-top:7px">
            Angka nilai dihitung dari empat pertimbangan dengan bobot tetap. Urutan menunjukkan mana yang lebih dahulu
            dibeli, bukan jumlah yang harus dibeli.
        </p>

        <div class="tanda">
            <div>
                <div>Jakarta, <?= e(date('d-m-Y')) ?></div>
                <div style="margin-top:2px">Pemilik</div>
                <div class="garis">Nama dan tanda tangan</div>
            </div>
        </div>
    <?php endif; ?>
</div>
</body>
</html>
