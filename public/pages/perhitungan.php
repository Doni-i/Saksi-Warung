<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_login();

$page_title = 'Perhitungan SAW';
$page_desc = 'Matriks keputusan, normalisasi, terbobot, dan nilai preferensi. Halaman ini hanya menampilkan hitungan.';
$bobot = ringkasan_bobot($conn);

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['simpan'])) {
    cek_role(['admin']);
    $data = hitung_saw($conn);
    if (!$bobot['valid'] || !$data['lengkap'] || !$data['alternatif']) {
        set_flash('danger', 'Hasil tidak disimpan karena bobot belum 1,0000 atau matriks belum lengkap.');
        redirect_to('/pages/perhitungan.php');
    }

    $tanggal = date('Y-m-d H:i:s');
    $oleh = (int) $_SESSION['id_user'];
    $conn->begin_transaction();
    try {
        $stmt = $conn->prepare(
            'INSERT INTO hasil (tanggal_hitung, dibuat_oleh, id_alternatif, kode_alternatif_snap, nama_barang_snap, satuan_snap, nilai_preferensi, peringkat)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
        );
        foreach ($data['urut'] as $alt) {
            $ida = (int) $alt['id_alternatif'];
            $v = $data['preferensi'][$ida];
            $peringkat = $data['peringkat'][$ida];
            $stmt->bind_param('siisssdi', $tanggal, $oleh, $ida, $alt['kode_alternatif'], $alt['nama_barang'], $alt['satuan'], $v, $peringkat);
            $stmt->execute();
        }
        $stmt->close();
        $conn->commit();
        set_flash('success', 'Hasil perhitungan disimpan.');
        redirect_to('/pages/laporan.php?tanggal=' . urlencode($tanggal));
    } catch (mysqli_sql_exception $ex) {
        $conn->rollback();
        set_flash('danger', 'Gagal menyimpan hasil: ' . $ex->getMessage());
        redirect_to('/pages/perhitungan.php');
    }
}

$data = hitung_saw($conn);
$warna = ['var(--c1)', 'var(--c2)', 'var(--c3)', 'var(--c4)', 'var(--c5)', 'var(--c6)'];
$peta_warna = [];
foreach ($data['kriteria'] as $i => $kri) {
    $peta_warna[(int) $kri['id_kriteria']] = $warna[$i % count($warna)];
}

function segmen_bar(array $kontribusi, array $kriteria, array $peta_warna, float $total): string
{
    if ($total <= 0) {
        return '<span style="width:100%;background:var(--bg-subtle)"></span>';
    }
    $html = '';
    foreach ($kriteria as $kri) {
        $idk = (int) $kri['id_kriteria'];
        $bagian = (float) ($kontribusi[$idk] ?? 0);
        $lebar = $bagian / $total * 100;
        if ($lebar <= 0) {
            continue;
        }
        $html .= '<span style="width:' . number_format($lebar, 2, '.', '') . '%;background:' . $peta_warna[$idk] . '" title="' . e($kri['kode_kriteria']) . ' ' . format_angka($bagian) . '"></span>';
    }
    return $html;
}

include __DIR__ . '/../../includes/header.php';
?>
<?php if (!$bobot['valid']): ?>
    <div class="notice notice-warn">
        Total bobot kriteria <?= format_angka($bobot['total']) ?>, wajib tepat 1,0000. Perhitungan ditampilkan sebagai pratinjau tetapi belum sah.
    </div>
<?php endif; ?>

<?php if (!$data['lengkap']): ?>
    <div class="notice notice-warn">
        Matriks penilaian belum lengkap. Lengkapi semua sel pada halaman Penilaian agar seluruh langkah dapat dihitung.
    </div>
<?php endif; ?>

<div class="card mb-3">
    <div class="card-head">
        <div>
            <h2 class="card-title">Rincian langkah</h2>
            <p class="card-note">Nilai terkecil dan terbesar per kriteria dipakai untuk normalisasi.</p>
        </div>
        <div class="segmented" role="tablist">
            <button role="tab" aria-selected="true" data-panel="panel-x">Matriks X</button>
            <button role="tab" aria-selected="false" data-panel="panel-r">Normalisasi R</button>
            <button role="tab" aria-selected="false" data-panel="panel-w">Terbobot W&times;R</button>
        </div>
    </div>

    <div id="panel-x" class="table-wrap">
        <table class="tbl">
            <thead>
            <tr>
                <th style="width:56px">Kode</th><th>Barang</th>
                <?php foreach ($data['kriteria'] as $kri): ?><th class="num" style="width:64px"><?= e($kri['kode_kriteria']) ?></th><?php endforeach; ?>
            </tr>
            </thead>
            <tbody>
            <?php foreach ($data['alternatif'] as $alt): ?>
                <tr>
                    <td class="mono"><?= e($alt['kode_alternatif']) ?></td>
                    <td><?= e($alt['nama_barang']) ?></td>
                    <?php foreach ($data['kriteria'] as $kri): ?>
                        <td class="num"><?= (int) ($data['nilai'][(int) $alt['id_alternatif']][(int) $kri['id_kriteria']] ?? 0) ?></td>
                    <?php endforeach; ?>
                </tr>
            <?php endforeach; ?>
            </tbody>
            <tfoot>
            <tr>
                <td colspan="2" class="muted">Nilai terkecil / terbesar</td>
                <?php foreach ($data['kriteria'] as $kri): ?>
                    <td class="num"><?= (int) $data['min'][(int) $kri['id_kriteria']] ?> / <?= (int) $data['max'][(int) $kri['id_kriteria']] ?></td>
                <?php endforeach; ?>
            </tr>
            </tfoot>
        </table>
    </div>

    <div id="panel-r" class="table-wrap" hidden>
        <table class="tbl">
            <thead>
            <tr>
                <th style="width:56px">Kode</th><th>Barang</th>
                <?php foreach ($data['kriteria'] as $kri): ?><th class="num" style="width:80px"><?= e($kri['kode_kriteria']) ?></th><?php endforeach; ?>
            </tr>
            </thead>
            <tbody>
            <?php foreach ($data['alternatif'] as $alt): ?>
                <tr>
                    <td class="mono"><?= e($alt['kode_alternatif']) ?></td>
                    <td><?= e($alt['nama_barang']) ?></td>
                    <?php foreach ($data['kriteria'] as $kri): ?>
                        <td class="num"><?= format_angka($data['normal'][(int) $alt['id_alternatif']][(int) $kri['id_kriteria']] ?? 0) ?></td>
                    <?php endforeach; ?>
                </tr>
            <?php endforeach; ?>
            </tbody>
        </table>
    </div>

    <div id="panel-w" class="table-wrap" hidden>
        <table class="tbl">
            <thead>
            <tr>
                <th style="width:56px">Kode</th><th>Barang</th>
                <?php foreach ($data['kriteria'] as $kri): ?><th class="num" style="width:80px"><?= e($kri['kode_kriteria']) ?></th><?php endforeach; ?>
                <th class="num" style="width:88px">V</th>
            </tr>
            </thead>
            <tbody>
            <?php foreach ($data['alternatif'] as $alt): $ida = (int) $alt['id_alternatif']; ?>
                <tr>
                    <td class="mono"><?= e($alt['kode_alternatif']) ?></td>
                    <td><?= e($alt['nama_barang']) ?></td>
                    <?php foreach ($data['kriteria'] as $kri): ?>
                        <td class="num"><?= format_angka($data['terbobot'][$ida][(int) $kri['id_kriteria']] ?? 0) ?></td>
                    <?php endforeach; ?>
                    <td class="num fw-semibold"><?= format_angka($data['preferensi'][$ida]) ?></td>
                </tr>
            <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <div class="card-body small" style="border-top:1px solid var(--border);padding:12px 16px;color:var(--text-muted)">
        Benefit: nilai dibagi nilai terbesar. Cost: nilai terkecil dibagi nilai. Bila V sama, urutan ditentukan nilai
        normalisasi pada kriteria berbobot terbesar, lalu kode barang.
    </div>
</div>

<?php if (($_SESSION['role'] ?? '') === 'admin'): ?>
    <form method="post" class="action-bar"><?= csrf_field() ?>
        <div class="hint">Menyimpan akan membekukan angka saat ini sebagai arsip laporan.</div>
        <div class="ms-auto d-flex gap-2">
            <a class="btn btn-secondary" href="<?= e($BASE_URL) ?>/pages/laporan.php">Laporan</a>
            <button class="btn btn-primary" type="submit" name="simpan" value="1">Simpan hasil</button>
        </div>
    </form>
<?php endif; ?>

<script>
    (function () {
        var tombol = document.querySelectorAll('.segmented [data-panel]');
        tombol.forEach(function (b) {
            b.addEventListener('click', function () {
                tombol.forEach(function (x) {
                    x.setAttribute('aria-selected', x === b ? 'true' : 'false');
                    document.getElementById(x.dataset.panel).hidden = x !== b;
                });
            });
        });
    })();
</script>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
