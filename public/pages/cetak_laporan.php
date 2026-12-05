<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_login();

$tanggal = (string) ($_GET['tanggal'] ?? '');
$rincian = [];
$kepala = null;
if ($tanggal !== '') {
    $stmt = $conn->prepare(
        'SELECT h.*, u.nama_lengkap FROM hasil h JOIN users u ON u.id_user = h.dibuat_oleh
         WHERE h.tanggal_hitung = ? ORDER BY h.peringkat ASC'
    );
    $stmt->bind_param('s', $tanggal);
    $stmt->execute();
    $rincian = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
    $stmt->close();
    if ($rincian) {
        $kepala = $rincian[0];
    }
}
?>
<!doctype html>
<html lang="id" data-bs-theme="light">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Cetak Laporan</title>
    <link rel="icon" href="<?= e($BASE_URL) ?>/favicon.svg" type="image/svg+xml">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/bootstrap.min.css">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/app.css?v=<?= e(CSS_V) ?>">
    <style>
        body { background: #fff; }
        .lembar { max-width: 780px; margin: 0 auto; padding: 28px 24px 64px; }
        .kop { border-bottom: 2px solid var(--text-primary); padding-bottom: 14px; margin-bottom: 18px; display: flex; gap: 12px; align-items: flex-start; }
        .kop-teks { min-width: 0; overflow-wrap: anywhere; }
        .kop-teks { flex: 1; }
        .kop-judul { font-size: 16px; font-weight: 600; letter-spacing: -0.01em; }
        .kop-sub { font-size: 12px; color: var(--text-muted); }
        .meta { display: grid; gap: 1px; font-size: 10.5px; margin-bottom: 10px; }
        .meta div span:first-child { display: inline-block; min-width: 148px; color: var(--text-muted); }
        .tbl { border: 1px solid var(--border); border-radius: var(--radius-lg); overflow: hidden; }
        .tbl tbody td { padding: 5px 10px; font-size: 10.5px; line-height: 1.35; }
        .tbl thead th { padding: 0 10px 5px; font-size: 9px; }
        .tbl thead th { background: transparent !important; }
        .tanda-tangan { margin-top: 18px; display: flex; justify-content: flex-end; }
        .ttd { text-align: center; font-size: 10.5px; }
        .ttd-garis { border-top: 1px solid var(--text-primary); width: 180px; margin: 36px auto 0; padding-top: 3px; }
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
        <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/laporan.php?tanggal=<?= urlencode($tanggal) ?>">Kembali</a>
        <button class="btn btn-primary btn-sm" onclick="window.print()">Cetak</button>
    </div>

    <?php if (!$rincian): ?>
        <div class="notice notice-warn">Data perhitungan itu tidak ditemukan.</div>
    <?php else: ?>
        <div class="kop">
            <span class="brand-mark" style="width:32px;height:32px;font-size:12px">SW</span>
            <div class="kop-teks">
                <div class="kop-judul"><?= e(APP_NAME) ?></div>
                <div class="kop-sub"><?= e(APP_SUB) ?></div>
                <div class="kop-sub">Laporan prioritas belanja barang</div>
            </div>
        </div>

        <div class="meta">
            <div><span>Tanggal perhitungan</span><span>: <?= e(date('d-m-Y H:i', strtotime($kepala['tanggal_hitung']))) ?></span></div>
            <div><span>Disusun oleh</span><span>: <?= e($kepala['nama_lengkap']) ?></span></div>
            <div><span>Jumlah barang</span><span>: <?= count($rincian) ?></span></div>
        </div>

        <table class="tbl">
            <thead>
            <tr>
                <th style="width:76px">Peringkat</th>
                <th style="width:64px">Kode</th>
                <th>Barang</th>
                <th style="width:110px">Satuan</th>
                <th class="num" style="width:130px">Nilai preferensi</th>
            </tr>
            </thead>
            <tbody>
            <?php foreach ($rincian as $row): ?>
                <tr>
                    <td><span class="rank-badge <?= (int) $row['peringkat'] === 1 ? 'is-top' : '' ?>"><?= (int) $row['peringkat'] ?></span></td>
                    <td class="mono"><?= e($row['kode_alternatif_snap']) ?></td>
                    <td><?= e($row['nama_barang_snap']) ?></td>
                    <td class="muted"><?= e($row['satuan_snap']) ?></td>
                    <td class="num"><?= format_angka($row['nilai_preferensi']) ?></td>
                </tr>
            <?php endforeach; ?>
            </tbody>
        </table>

        <p class="small" style="color:var(--text-muted);font-size:10px;margin-top:8px">
            Urutan di atas menunjukkan barang yang perlu dibelanjakan lebih dahulu, dihitung dari bobot kriteria
            yang ditetapkan pada halaman kriteria. Nilai preferensi yang lebih besar menunjukkan prioritas yang lebih tinggi.
        </p>

        <div class="tanda-tangan">
            <div class="ttd">
                <div>Jakarta, <?= e(date('d-m-Y', strtotime($kepala['tanggal_hitung']))) ?></div>
                <div style="color:var(--text-muted)">Pemilik</div>
                <div class="ttd-garis">Nama dan tanda tangan</div>
            </div>
        </div>
    <?php endif; ?>
</div>
</body>
</html>
