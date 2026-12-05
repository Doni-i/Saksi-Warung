<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_role(['admin']);

$page_title = 'Data Penilaian';
$page_desc = 'Nilai tiap alternatif pada tiap kriteria. Setelah disimpan, perangkingan langsung diperbarui.';
$crumb = 'Data penilaian';

$kriteria = $conn->query('SELECT * FROM kriteria ORDER BY kode_kriteria ASC')->fetch_all(MYSQLI_ASSOC);
$alternatif = $conn->query('SELECT * FROM alternatif ORDER BY id_alternatif ASC')->fetch_all(MYSQLI_ASSOC);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $sub_valid = [];
    foreach ($conn->query('SELECT id_sub, id_kriteria FROM sub_kriteria')->fetch_all(MYSQLI_ASSOC) as $row) {
        $sub_valid[(int) $row['id_sub']] = (int) $row['id_kriteria'];
    }

    $tersimpan = 0;
    foreach (($_POST['nilai'] ?? []) as $id_alternatif => $per_kriteria) {
        foreach ($per_kriteria as $id_kriteria => $id_sub) {
            $id_alternatif = (int) $id_alternatif;
            $id_kriteria = (int) $id_kriteria;
            $id_sub = (int) $id_sub;
            if ($id_sub <= 0 || !isset($sub_valid[$id_sub]) || $sub_valid[$id_sub] !== $id_kriteria) {
                continue;
            }
            $stmt = $conn->prepare(
                'INSERT INTO penilaian (id_alternatif, id_kriteria, id_sub) VALUES (?, ?, ?) AS baru
                 ON DUPLICATE KEY UPDATE id_sub = baru.id_sub'
            );
            $stmt->bind_param('iii', $id_alternatif, $id_kriteria, $id_sub);
            $stmt->execute();
            $stmt->close();
            $tersimpan++;
        }
    }
    set_flash('success', 'Penilaian disimpan. Urutan belanja sudah diperbarui.');
    redirect_to('/index.php');
}

$sub = [];
foreach ($conn->query('SELECT * FROM sub_kriteria ORDER BY id_kriteria ASC, nilai ASC')->fetch_all(MYSQLI_ASSOC) as $row) {
    $sub[(int) $row['id_kriteria']][] = $row;
}
$terpilih = [];
foreach ($conn->query('SELECT id_alternatif, id_kriteria, id_sub FROM penilaian')->fetch_all(MYSQLI_ASSOC) as $row) {
    $terpilih[(int) $row['id_alternatif']][(int) $row['id_kriteria']] = (int) $row['id_sub'];
}

$jumlah_sel = count($kriteria) * count($alternatif);
$jumlah_isi = 0;
foreach ($alternatif as $alt) {
    foreach ($kriteria as $kri) {
        if (isset($terpilih[(int) $alt['id_alternatif']][(int) $kri['id_kriteria']])) {
            $jumlah_isi++;
        }
    }
}
$bobot = ringkasan_bobot($conn);

include __DIR__ . '/../../includes/header.php';
?>
<?php if (!$bobot['valid']): ?>
    <div class="notice notice-warn">Total bobot kriteria belum 1,0000. Perbaiki dulu di halaman Kriteria.</div>
<?php endif; ?>

<div class="d-flex align-items-center gap-2 mb-3">
    <span class="badge <?= ($jumlah_sel > 0 && $jumlah_isi >= $jumlah_sel) ? 'is-ok' : 'is-warn' ?>"><?= $jumlah_isi ?> dari <?= $jumlah_sel ?> terisi</span>
    <span class="small" style="color:var(--text-subtle)">Empat pertimbangan diisi menurut penglihatan dan ingatan, tanpa catatan transaksi.</span>
</div>

<form method="post"><?= csrf_field() ?>
    <div class="card">
        <div class="table-wrap">
            <table class="tbl matriks-penilaian">
                <thead>
                <tr>
                    <th style="min-width:170px">Barang</th>
                    <?php foreach ($kriteria as $kri): ?>
                        <th style="min-width:190px">
                            <?= e($kri['kode_kriteria']) ?><br>
                            <span class="fw-normal" style="font-size:11px;text-transform:none;letter-spacing:0"><?= e($kri['nama_kriteria']) ?></span><br>
                            <span class="badge <?= $kri['atribut'] === 'benefit' ? 'is-brand' : '' ?>"><?= e($kri['atribut']) ?></span>
                        </th>
                    <?php endforeach; ?>
                </tr>
                </thead>
                <tbody>
                    <?php foreach ($alternatif as $alt): $ida = (int) $alt['id_alternatif']; ?>
                        <tr>
                            <td>
                                <?= e($alt['nama_barang']) ?>
                                <div class="small muted"><?= e($alt['satuan']) ?></div>
                            </td>
                            <?php foreach ($kriteria as $kri): $idk = (int) $kri['id_kriteria']; ?>
                                <td>
                                    <select class="form-select form-select-sm" name="nilai[<?= $ida ?>][<?= $idk ?>]">
                                        <option value="0">belum diisi</option>
                                        <?php foreach ($sub[$idk] ?? [] as $opsi): ?>
                                            <option value="<?= (int) $opsi['id_sub'] ?>" <?= ($terpilih[$ida][$idk] ?? 0) === (int) $opsi['id_sub'] ? 'selected' : '' ?>>
                                                <?= (int) $opsi['nilai'] ?> &middot; <?= e($opsi['keterangan']) ?>
                                            </option>
                                        <?php endforeach; ?>
                                    </select>
                                </td>
                            <?php endforeach; ?>
                        </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
    </div>
    <div class="action-bar">
        <div class="hint">Isian kosong tidak mengubah nilai sebelumnya.</div>
        <div class="ms-auto d-flex gap-2">
            <a class="btn btn-secondary" href="<?= e($BASE_URL) ?>/index.php">Lihat urutan</a>
            <button class="btn btn-primary" type="submit">Simpan penilaian</button>
        </div>
    </div>
</form>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
