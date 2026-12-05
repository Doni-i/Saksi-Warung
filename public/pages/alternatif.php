<?php
require_once __DIR__ . '/../../config/koneksi.php';
cek_role(['admin']);

$page_title = 'Data Alternatif';
$page_desc = 'Alternatif yang dinilai, beserta nilai setiap kriteria.';
$crumb = 'Data alternatif';
$galat = null;

$kriteria = $conn->query('SELECT * FROM kriteria ORDER BY kode_kriteria ASC')->fetch_all(MYSQLI_ASSOC);
$sub = [];
foreach ($conn->query('SELECT * FROM sub_kriteria ORDER BY id_kriteria ASC, nilai ASC')->fetch_all(MYSQLI_ASSOC) as $row) {
    $sub[(int) $row['id_kriteria']][] = $row;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $aksi = (string) ($_POST['aksi'] ?? '');

    if ($aksi === 'hapus') {
        $id = (int) ($_POST['id_alternatif'] ?? 0);
        $stmt = $conn->prepare('DELETE FROM alternatif WHERE id_alternatif = ?');
        $stmt->bind_param('i', $id);
        $stmt->execute();
        $stmt->close();
        set_flash('success', 'Barang dihapus beserta nilainya.');
        redirect_to('/pages/alternatif.php');
    }

    $kode = strtoupper(trim((string) ($_POST['kode_alternatif'] ?? '')));
    $nama = trim((string) ($_POST['nama_barang'] ?? ''));
    $satuan = trim((string) ($_POST['satuan'] ?? ''));
    $nilai = $_POST['nilai'] ?? [];

    $sub_valid = [];
    foreach ($conn->query('SELECT id_sub, id_kriteria FROM sub_kriteria')->fetch_all(MYSQLI_ASSOC) as $row) {
        $sub_valid[(int) $row['id_sub']] = (int) $row['id_kriteria'];
    }

    $bersih = [];
    $kurang = [];
    foreach ($kriteria as $kri) {
        $idk = (int) $kri['id_kriteria'];
        $id_sub = (int) ($nilai[$idk] ?? 0);
        if ($id_sub <= 0 || !isset($sub_valid[$id_sub]) || $sub_valid[$id_sub] !== $idk) {
            $kurang[] = $kri['kode_kriteria'];
        } else {
            $bersih[$idk] = $id_sub;
        }
    }

    if ($kode === '' || $nama === '' || $satuan === '') {
        $galat = 'Kode, nama barang, dan satuan wajib diisi.';
    } elseif ($kurang) {
        $galat = 'Nilai belum lengkap untuk ' . implode(', ', $kurang) . '.';
    } else {
        try {
            $conn->begin_transaction();
            if ($aksi === 'ubah') {
                $id = (int) ($_POST['id_alternatif'] ?? 0);
                $stmt = $conn->prepare('UPDATE alternatif SET kode_alternatif = ?, nama_barang = ?, satuan = ? WHERE id_alternatif = ?');
                $stmt->bind_param('sssi', $kode, $nama, $satuan, $id);
                $stmt->execute();
                $stmt->close();
            } else {
                $stmt = $conn->prepare('INSERT INTO alternatif (kode_alternatif, nama_barang, satuan) VALUES (?, ?, ?)');
                $stmt->bind_param('sss', $kode, $nama, $satuan);
                $stmt->execute();
                $id = (int) $conn->insert_id;
                $stmt->close();
            }

            $stmt = $conn->prepare(
                'INSERT INTO penilaian (id_alternatif, id_kriteria, id_sub) VALUES (?, ?, ?) AS baru
                 ON DUPLICATE KEY UPDATE id_sub = baru.id_sub'
            );
            foreach ($bersih as $idk => $id_sub) {
                $stmt->bind_param('iii', $id, $idk, $id_sub);
                $stmt->execute();
            }
            $stmt->close();
            $conn->commit();
            set_flash('success', $aksi === 'ubah' ? 'Barang dan nilainya diperbarui.' : 'Barang ditambahkan beserta nilainya.');
            redirect_to('/pages/alternatif.php');
        } catch (mysqli_sql_exception $ex) {
            $conn->rollback();
            $galat = str_contains($ex->getMessage(), 'Duplicate') ? 'Kode barang sudah dipakai.' : 'Gagal menyimpan: ' . $ex->getMessage();
        }
    }
}

$ubah = null;
$nilai_ubah = [];
if (isset($_GET['ubah'])) {
    $id = (int) $_GET['ubah'];
    $stmt = $conn->prepare('SELECT * FROM alternatif WHERE id_alternatif = ?');
    $stmt->bind_param('i', $id);
    $stmt->execute();
    $ubah = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    if ($ubah) {
        $stmt = $conn->prepare('SELECT id_kriteria, id_sub FROM penilaian WHERE id_alternatif = ?');
        $stmt->bind_param('i', $id);
        $stmt->execute();
        foreach ($stmt->get_result()->fetch_all(MYSQLI_ASSOC) as $row) {
            $nilai_ubah[(int) $row['id_kriteria']] = (int) $row['id_sub'];
        }
        $stmt->close();
    }
}

$daftar = $conn->query(
    'SELECT a.*, COUNT(p.id_penilaian) AS jumlah_nilai
     FROM alternatif a LEFT JOIN penilaian p ON p.id_alternatif = a.id_alternatif
     GROUP BY a.id_alternatif ORDER BY a.id_alternatif ASC'
)->fetch_all(MYSQLI_ASSOC);

include __DIR__ . '/../../includes/header.php';
?>
<?php if ($galat): ?><div class="notice notice-err"><?= e($galat) ?></div><?php endif; ?>

<div class="grid-2">
    <div class="card">
        <div class="table-wrap">
            <table class="tbl">
                <thead><tr><th style="width:70px">Kode</th><th>Nama Barang</th><th>Satuan</th><th class="num" style="width:96px">Nilai</th><th></th></tr></thead>
                <tbody>
                <?php foreach ($daftar as $row): ?>
                    <tr>
                        <td class="mono"><?= e($row['kode_alternatif']) ?></td>
                        <td><?= e($row['nama_barang']) ?></td>
                        <td><?= e($row['satuan']) ?></td>
                        <td class="num">
                            <span class="badge <?= (int) $row['jumlah_nilai'] >= count($kriteria) ? 'is-ok' : 'is-warn' ?>">
                                <?= (int) $row['jumlah_nilai'] ?> dari <?= count($kriteria) ?>
                            </span>
                        </td>
                        <td class="num">
                            <a class="btn btn-secondary btn-sm" href="?ubah=<?= (int) $row['id_alternatif'] ?>">Ubah</a>
                            <form method="post" class="d-inline" onsubmit="return confirm('Hapus barang ini beserta nilainya?');"><?= csrf_field() ?>
                                <input type="hidden" name="aksi" value="hapus">
                                <input type="hidden" name="id_alternatif" value="<?= (int) $row['id_alternatif'] ?>">
                                <button class="btn btn-danger btn-sm" type="submit">Hapus</button>
                            </form>
                        </td>
                    </tr>
                <?php endforeach; ?>
                <?php if (!$daftar): ?>
                    <tr><td colspan="5" class="text-center text-secondary py-3">Belum ada barang.</td></tr>
                <?php endif; ?>
                </tbody>
            </table>
        </div>
    </div>

    <div class="card">
        <div class="card-head"><h2 class="card-title"><?= $ubah ? 'Ubah barang' : 'Tambah barang' ?></h2></div>
        <div class="card-body">
            <form method="post"><?= csrf_field() ?>
                <input type="hidden" name="aksi" value="<?= $ubah ? 'ubah' : 'tambah' ?>">
                <?php if ($ubah): ?><input type="hidden" name="id_alternatif" value="<?= (int) $ubah['id_alternatif'] ?>"><?php endif; ?>
                <div class="field">
                    <label for="kode_alternatif">Kode</label>
                    <input class="input" id="kode_alternatif" name="kode_alternatif" value="<?= e($ubah['kode_alternatif'] ?? '') ?>" required maxlength="10">
                </div>
                <div class="field">
                    <label for="nama_barang">Nama barang</label>
                    <input class="input" id="nama_barang" name="nama_barang" value="<?= e($ubah['nama_barang'] ?? '') ?>" required maxlength="100">
                </div>
                <div class="field">
                    <label for="satuan">Satuan kulakan</label>
                    <input class="input" id="satuan" name="satuan" value="<?= e($ubah['satuan'] ?? '') ?>" placeholder="kilogram, kaleng, botol, boks, renteng, dus, bal" required maxlength="30">
                </div>
                <?php foreach ($kriteria as $kri): $idk = (int) $kri['id_kriteria']; ?>
                    <div class="field">
                        <label for="nilai<?= $idk ?>"><?= e($kri['kode_kriteria']) ?> <?= e($kri['nama_kriteria']) ?></label>
                        <select class="select" id="nilai<?= $idk ?>" name="nilai[<?= $idk ?>]" required>
                            <option value="0">pilih</option>
                            <?php foreach ($sub[$idk] ?? [] as $opsi): ?>
                                <option value="<?= (int) $opsi['id_sub'] ?>" <?= ($nilai_ubah[$idk] ?? 0) === (int) $opsi['id_sub'] ? 'selected' : '' ?>>
                                    <?= (int) $opsi['nilai'] ?> &middot; <?= e($opsi['keterangan']) ?>
                                </option>
                            <?php endforeach; ?>
                        </select>
                    </div>
                <?php endforeach; ?>
                <div class="d-flex gap-2 mt-3">
                    <button class="btn btn-primary" type="submit">Simpan</button>
                    <?php if ($ubah): ?><a class="btn btn-secondary" href="<?= e($BASE_URL) ?>/pages/alternatif.php">Batal</a><?php endif; ?>
                </div>
            </form>
        </div>
    </div>
</div>
<?php include __DIR__ . '/../../includes/footer.php'; ?>
