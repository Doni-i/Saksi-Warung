<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_role(['admin']);

$page_title = 'Data Sub Kriteria';
$page_desc = 'Skala penilaian tiap kriteria, supaya kondisi barang bisa diisi tanpa catatan transaksi.';
$galat = null;
$daftar_kriteria = $conn->query('SELECT * FROM kriteria ORDER BY kode_kriteria ASC')->fetch_all(MYSQLI_ASSOC);
$pilih = (int) ($_GET['kriteria'] ?? ($daftar_kriteria[0]['id_kriteria'] ?? 0));

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $aksi = (string) ($_POST['aksi'] ?? '');
    $id_kriteria = (int) ($_POST['id_kriteria'] ?? 0);
    $pilih = $id_kriteria;

    if ($aksi === 'hapus') {
        $id = (int) ($_POST['id_sub'] ?? 0);
        try {
            $stmt = $conn->prepare('DELETE FROM sub_kriteria WHERE id_sub = ?');
            $stmt->bind_param('i', $id);
            $stmt->execute();
            $stmt->close();
            set_flash('success', 'Sub kriteria dihapus.');
        } catch (mysqli_sql_exception $ex) {
            set_flash('danger', 'Sub kriteria masih dipakai pada penilaian, ubah nilai barang terlebih dahulu.');
        }
        redirect_to('/pages/sub_kriteria.php?kriteria=' . $id_kriteria);
    }

    $keterangan = trim((string) ($_POST['keterangan'] ?? ''));
    $nilai = (int) ($_POST['nilai'] ?? 0);

    if ($keterangan === '' || $nilai < 1) {
        $galat = 'Keterangan wajib diisi dan nilai minimal 1.';
    } else {
        try {
            if ($aksi === 'ubah') {
                $id = (int) ($_POST['id_sub'] ?? 0);
                $stmt = $conn->prepare('UPDATE sub_kriteria SET keterangan = ?, nilai = ? WHERE id_sub = ?');
                $stmt->bind_param('sii', $keterangan, $nilai, $id);
                $stmt->execute();
                $stmt->close();
                set_flash('success', 'Sub kriteria diperbarui.');
            } else {
                $stmt = $conn->prepare('INSERT INTO sub_kriteria (id_kriteria, keterangan, nilai) VALUES (?, ?, ?)');
                $stmt->bind_param('isi', $id_kriteria, $keterangan, $nilai);
                $stmt->execute();
                $stmt->close();
                set_flash('success', 'Sub kriteria ditambahkan.');
            }
            redirect_to('/pages/sub_kriteria.php?kriteria=' . $id_kriteria);
        } catch (mysqli_sql_exception $ex) {
            $galat = str_contains($ex->getMessage(), 'Duplicate') ? 'Nilai itu sudah ada pada kriteria ini.' : 'Gagal menyimpan: ' . $ex->getMessage();
        }
    }
}

$ubah = null;
if (isset($_GET['ubah'])) {
    $id = (int) $_GET['ubah'];
    $stmt = $conn->prepare('SELECT * FROM sub_kriteria WHERE id_sub = ?');
    $stmt->bind_param('i', $id);
    $stmt->execute();
    $ubah = $stmt->get_result()->fetch_assoc();
    $stmt->close();
}

$daftar = [];
if ($pilih > 0) {
    $stmt = $conn->prepare('SELECT * FROM sub_kriteria WHERE id_kriteria = ? ORDER BY nilai ASC');
    $stmt->bind_param('i', $pilih);
    $stmt->execute();
    $daftar = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
    $stmt->close();
}

include __DIR__ . '/../../includes/header.php';
?>

<?php if ($galat): ?>
    <div class="alert alert-danger py-2"><?= e($galat) ?></div>
<?php endif; ?>

<div class="row g-3">
    <div class="col-lg-7">
        <div class="card kartu">
            <div class="card-body pb-2">
                <form method="get" class="d-flex align-items-end gap-2">
                    <div>
                        <label class="form-label small mb-1" for="kriteria">Kriteria</label>
                        <select class="form-select form-select-sm" id="kriteria" name="kriteria" onchange="this.form.submit()">
                            <?php foreach ($daftar_kriteria as $kri): ?>
                                <option value="<?= (int) $kri['id_kriteria'] ?>" <?= $pilih === (int) $kri['id_kriteria'] ? 'selected' : '' ?>>
                                    <?= e($kri['kode_kriteria']) ?> &middot; <?= e($kri['nama_kriteria']) ?>
                                </option>
                            <?php endforeach; ?>
                        </select>
                    </div>
                </form>
            </div>
            <div class="table-responsive">
                <table class="table table-sm align-middle mb-0 table-angka">
                    <thead><tr><th style="width:80px">Nilai</th><th>Keterangan</th><th></th></tr></thead>
                    <tbody>
                    <?php foreach ($daftar as $row): ?>
                        <tr>
                            <td><?= (int) $row['nilai'] ?></td>
                            <td><?= e($row['keterangan']) ?></td>
                            <td class="text-end">
                                <a class="btn btn-sm btn-outline-secondary" href="?kriteria=<?= $pilih ?>&amp;ubah=<?= (int) $row['id_sub'] ?>">Ubah</a>
                                <form method="post" class="d-inline" onsubmit="return confirm('Hapus sub kriteria ini?');"><?= csrf_field() ?>
                                    <input type="hidden" name="aksi" value="hapus">
                                    <input type="hidden" name="id_kriteria" value="<?= $pilih ?>">
                                    <input type="hidden" name="id_sub" value="<?= (int) $row['id_sub'] ?>">
                                    <button class="btn btn-sm btn-outline-danger" type="submit">Hapus</button>
                                </form>
                            </td>
                        </tr>
                    <?php endforeach; ?>
                    <?php if (!$daftar): ?>
                        <tr><td colspan="3" class="text-center text-secondary py-3">Belum ada sub kriteria.</td></tr>
                    <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    <div class="col-lg-5">
        <div class="card kartu">
            <div class="card-body">
                <h2 class="h6 mb-3"><?= $ubah ? 'Ubah sub kriteria' : 'Tambah sub kriteria' ?></h2>
                <form method="post"><?= csrf_field() ?>
                    <input type="hidden" name="aksi" value="<?= $ubah ? 'ubah' : 'tambah' ?>">
                    <input type="hidden" name="id_kriteria" value="<?= $pilih ?>">
                    <?php if ($ubah): ?>
                        <input type="hidden" name="id_sub" value="<?= (int) $ubah['id_sub'] ?>">
                    <?php endif; ?>
                    <div class="mb-2">
                        <label class="form-label small" for="nilai">Nilai</label>
                        <input class="form-control form-control-sm" id="nilai" name="nilai" type="number" min="1" max="99" value="<?= e($ubah['nilai'] ?? '') ?>" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small" for="keterangan">Keterangan</label>
                        <input class="form-control form-control-sm" id="keterangan" name="keterangan" value="<?= e($ubah['keterangan'] ?? '') ?>" required maxlength="100">
                    </div>
                    <button class="btn btn-primary btn-sm" type="submit">Simpan</button>
                    <?php if ($ubah): ?>
                        <a class="btn btn-outline-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/sub_kriteria.php?kriteria=<?= $pilih ?>">Batal</a>
                    <?php endif; ?>
                </form>
            </div>
        </div>
    </div>
</div>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
