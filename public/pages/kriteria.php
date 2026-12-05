<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_role(['admin']);

$page_title = 'Data Kriteria';
$page_desc = 'Empat pertimbangan yang dipakai menilai barang, masing-masing dengan atribut dan bobot. Seluruh bobot harus berjumlah 1,0000.';
$galat = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $aksi = (string) ($_POST['aksi'] ?? '');

    if ($aksi === 'hapus') {
        $id = (int) ($_POST['id_kriteria'] ?? 0);
        $stmt = $conn->prepare('DELETE FROM kriteria WHERE id_kriteria = ?');
        $stmt->bind_param('i', $id);
        $stmt->execute();
        $stmt->close();
        set_flash('success', 'Kriteria dihapus beserta sub kriteria dan nilainya.');
        redirect_to('/pages/kriteria.php');
    }

    $kode = strtoupper(trim((string) ($_POST['kode_kriteria'] ?? '')));
    $nama = trim((string) ($_POST['nama_kriteria'] ?? ''));
    $atribut = (string) ($_POST['atribut'] ?? '');
    $bobot = (float) str_replace(',', '.', (string) ($_POST['bobot'] ?? '0'));

    if ($kode === '' || $nama === '') {
        $galat = 'Kode dan nama kriteria wajib diisi.';
    } elseif (!in_array($atribut, ['benefit', 'cost'], true)) {
        $galat = 'Atribut harus benefit atau cost.';
    } elseif ($bobot <= 0 || $bobot > 1) {
        $galat = 'Bobot harus lebih besar dari 0 dan paling besar 1.';
    } else {
        try {
            if ($aksi === 'ubah') {
                $id = (int) ($_POST['id_kriteria'] ?? 0);
                $stmt = $conn->prepare('UPDATE kriteria SET kode_kriteria = ?, nama_kriteria = ?, atribut = ?, bobot = ? WHERE id_kriteria = ?');
                $stmt->bind_param('sssdi', $kode, $nama, $atribut, $bobot, $id);
                $stmt->execute();
                $stmt->close();
                set_flash('success', 'Kriteria diperbarui.');
            } else {
                $stmt = $conn->prepare('INSERT INTO kriteria (kode_kriteria, nama_kriteria, atribut, bobot) VALUES (?, ?, ?, ?)');
                $stmt->bind_param('sssd', $kode, $nama, $atribut, $bobot);
                $stmt->execute();
                $stmt->close();
                set_flash('success', 'Kriteria ditambahkan.');
            }
            redirect_to('/pages/kriteria.php');
        } catch (mysqli_sql_exception $ex) {
            $galat = str_contains($ex->getMessage(), 'Duplicate') ? 'Kode kriteria sudah dipakai.' : 'Gagal menyimpan: ' . $ex->getMessage();
        }
    }
}

$ubah = null;
if (isset($_GET['ubah'])) {
    $id = (int) $_GET['ubah'];
    $stmt = $conn->prepare('SELECT * FROM kriteria WHERE id_kriteria = ?');
    $stmt->bind_param('i', $id);
    $stmt->execute();
    $ubah = $stmt->get_result()->fetch_assoc();
    $stmt->close();
}

$daftar = $conn->query('SELECT * FROM kriteria ORDER BY kode_kriteria ASC')->fetch_all(MYSQLI_ASSOC);
$bobot = ringkasan_bobot($conn);

include __DIR__ . '/../../includes/header.php';
?>

<?php if ($galat): ?>
    <div class="alert alert-danger py-2"><?= e($galat) ?></div>
<?php endif; ?>

<?php if (!$bobot['valid']): ?>
    <div class="alert alert-warning py-2">
        Total bobot harus tepat 1,0000 agar perhitungan dapat dijalankan. Selisih saat ini
        <?= format_angka(1 - $bobot['total']) ?>.
    </div>
<?php endif; ?>

<?php if ($daftar): ?>
    <div class="card mb-3">
        <div class="card-body" style="padding:16px 20px">
            <div class="d-flex justify-content-between align-items-baseline mb-2">
                <span class="step-label mb-0">Sebaran bobot</span>
                <span class="small muted">Total <?= format_angka($bobot['total']) ?></span>
            </div>
            <div class="bar bar-lg">
                <?php $warna_bobot = ['var(--c1)', 'var(--c2)', 'var(--c3)', 'var(--c4)', 'var(--c5)', 'var(--c6)']; ?>
                <?php foreach ($daftar as $i => $kri): ?>
                    <?php $lebar = $bobot['total'] > 0 ? (float) $kri['bobot'] / $bobot['total'] * 100 : 0; ?>
                    <span style="width:<?= number_format($lebar, 2, '.', '') ?>%;background:<?= $warna_bobot[$i % count($warna_bobot)] ?>" title="<?= e($kri['kode_kriteria']) ?>"></span>
                <?php endforeach; ?>
            </div>
            <div class="legend">
                <?php foreach ($daftar as $i => $kri): ?>
                    <span><i style="background:<?= $warna_bobot[$i % count($warna_bobot)] ?>"></i><?= e($kri['kode_kriteria']) ?> <?= e($kri['nama_kriteria']) ?> <b style="color:var(--text-primary)"><?= format_angka($kri['bobot']) ?></b></span>
                <?php endforeach; ?>
            </div>
        </div>
    </div>
<?php endif; ?>

<div class="row g-3">
    <div class="col-lg-7">
        <div class="card kartu">
            <div class="table-responsive">
                <table class="table table-sm align-middle mb-0 table-angka">
                    <thead>
                    <tr><th>Kode</th><th>Nama Kriteria</th><th>Atribut</th><th class="text-end">Bobot</th><th></th></tr>
                    </thead>
                    <tbody>
                    <?php foreach ($daftar as $row): ?>
                        <tr>
                            <td><?= e($row['kode_kriteria']) ?></td>
                            <td><?= e($row['nama_kriteria']) ?></td>
                            <td><span class="badge text-bg-<?= $row['atribut'] === 'benefit' ? 'primary' : 'warning' ?>"><?= e($row['atribut']) ?></span></td>
                            <td class="text-end"><?= format_angka($row['bobot']) ?></td>
                            <td class="text-end">
                                <a class="btn btn-sm btn-outline-secondary" href="?ubah=<?= (int) $row['id_kriteria'] ?>">Ubah</a>
                                <form method="post" class="d-inline" onsubmit="return confirm('Hapus kriteria ini beserta sub kriteria dan nilainya?');"><?= csrf_field() ?>
                                    <input type="hidden" name="aksi" value="hapus">
                                    <input type="hidden" name="id_kriteria" value="<?= (int) $row['id_kriteria'] ?>">
                                    <button class="btn btn-sm btn-outline-danger" type="submit">Hapus</button>
                                </form>
                            </td>
                        </tr>
                    <?php endforeach; ?>
                    <?php if (!$daftar): ?>
                        <tr><td colspan="5" class="text-center text-secondary py-3">Belum ada kriteria.</td></tr>
                    <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    <div class="col-lg-5">
        <div class="card kartu">
            <div class="card-body">
                <h2 class="h6 mb-3"><?= $ubah ? 'Ubah kriteria ' . e($ubah['kode_kriteria']) : 'Tambah kriteria' ?></h2>
                <form method="post"><?= csrf_field() ?>
                    <input type="hidden" name="aksi" value="<?= $ubah ? 'ubah' : 'tambah' ?>">
                    <?php if ($ubah): ?>
                        <input type="hidden" name="id_kriteria" value="<?= (int) $ubah['id_kriteria'] ?>">
                    <?php endif; ?>
                    <div class="mb-2">
                        <label class="form-label small" for="kode_kriteria">Kode</label>
                        <input class="form-control form-control-sm" id="kode_kriteria" name="kode_kriteria" value="<?= e($ubah['kode_kriteria'] ?? '') ?>" required maxlength="10">
                    </div>
                    <div class="mb-2">
                        <label class="form-label small" for="nama_kriteria">Nama kriteria</label>
                        <input class="form-control form-control-sm" id="nama_kriteria" name="nama_kriteria" value="<?= e($ubah['nama_kriteria'] ?? '') ?>" required maxlength="100">
                    </div>
                    <div class="mb-2">
                        <label class="form-label small" for="atribut">Atribut</label>
                        <select class="form-select form-select-sm" id="atribut" name="atribut">
                            <option value="benefit" <?= ($ubah['atribut'] ?? '') === 'benefit' ? 'selected' : '' ?>>benefit</option>
                            <option value="cost" <?= ($ubah['atribut'] ?? '') === 'cost' ? 'selected' : '' ?>>cost</option>
                        </select>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small" for="bobot">Bobot</label>
                        <input class="form-control form-control-sm" id="bobot" name="bobot" value="<?= e($ubah['bobot'] ?? '') ?>" placeholder="contoh 0.3500" required>
                    </div>
                    <button class="btn btn-primary btn-sm" type="submit">Simpan</button>
                    <?php if ($ubah): ?>
                        <a class="btn btn-outline-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/kriteria.php">Batal</a>
                    <?php endif; ?>
                </form>
            </div>
        </div>
    </div>
</div>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
