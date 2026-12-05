<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_login();

$page_title = 'Laporan';
$page_desc = 'Hasil perhitungan yang sudah disimpan, dapat dibuka dan dicetak ulang dengan angka saat disimpan.';
$daftar = $conn->query(
    'SELECT tanggal_hitung AS tanggal, COUNT(*) AS jumlah_barang,
            MAX(CASE WHEN peringkat = 1 THEN nama_barang_snap END) AS teratas
     FROM hasil GROUP BY tanggal_hitung ORDER BY tanggal DESC'
)->fetch_all(MYSQLI_ASSOC);

$tanggal = (string) ($_GET['tanggal'] ?? '');
if ($tanggal === '' && $daftar) {
    $tanggal = (string) $daftar[0]['tanggal'];
}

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

include __DIR__ . '/../../includes/header.php';
?>

<div class="row g-3">
    <div class="col-lg-5">
        <div class="card kartu">
            <div class="card-body pb-2">
                <h2 class="h6 mb-2">Sesi perhitungan tersimpan</h2>
            </div>
            <div class="table-responsive">
                <table class="table table-sm align-middle mb-0 table-angka">
                    <thead><tr><th>Tanggal</th><th>Barang</th><th></th></tr></thead>
                    <tbody>
                    <?php foreach ($daftar as $row): ?>
                        <tr class="<?= $row['tanggal'] === $tanggal ? 'table-active' : '' ?>">
                            <td class="mono"><?= e(date('d-m-Y H:i', strtotime($row['tanggal']))) ?></td>
                            <td><?= (int) $row['jumlah_barang'] ?></td>
                            <td class="text-end">
                                <a class="btn btn-sm btn-outline-secondary" href="?tanggal=<?= urlencode($row['tanggal']) ?>">Buka</a>
                            </td>
                        </tr>
                    <?php endforeach; ?>
                    <?php if (!$daftar): ?>
                        <tr><td colspan="3" class="text-center text-secondary py-3">Belum ada hasil yang disimpan.</td></tr>
                    <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    <div class="col-lg-7">
        <div class="card kartu">
            <div class="card-body">
                <?php if ($rincian): ?>
                    <div class="d-flex justify-content-between align-items-start mb-3">
                        <div>
                            <h2 class="h6 mb-1">Perhitungan <?= e(date('d-m-Y H:i', strtotime($kepala['tanggal_hitung']))) ?></h2>
                            <div class="text-secondary small">
                                <?= e(date('d-m-Y H:i', strtotime($kepala['tanggal_hitung']))) ?> &middot;
                                disimpan oleh <?= e($kepala['nama_lengkap']) ?>
                            </div>
                        </div>
                        <a class="btn btn-sm btn-primary no-print" target="_blank" href="<?= e($BASE_URL) ?>/pages/cetak_laporan.php?tanggal=<?= urlencode($tanggal) ?>">Cetak</a>
                    </div>
                    <div class="table-responsive">
                        <table class="table table-sm table-angka mb-0">
                            <thead><tr><th>Peringkat</th><th>Barang</th><th>Satuan</th><th class="text-end">Nilai preferensi</th></tr></thead>
                            <tbody>
                            <?php foreach ($rincian as $row): ?>
                                <tr>
                                    <td data-label="Peringkat"><?= (int) $row['peringkat'] ?></td>
                                    <td data-label="Barang"><?= e($row['nama_barang_snap']) ?></td>
                                    <td data-label="Satuan"><?= e($row['satuan_snap']) ?></td>
                                    <td class="num" data-label="Nilai preferensi"><?= format_angka($row['nilai_preferensi']) ?></td>
                                </tr>
                            <?php endforeach; ?>
                            </tbody>
                        </table>
                    </div>
                <?php else: ?>
                    <p class="text-secondary mb-0">Pilih salah satu sesi untuk melihat rincian.</p>
                <?php endif; ?>
            </div>
        </div>
    </div>
</div>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
