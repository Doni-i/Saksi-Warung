<?php
require_once __DIR__ . '/../config/koneksi.php';
cek_login();

$bobot = ringkasan_bobot($conn);
$data = hitung_saw($conn);
$siap = $bobot['valid'] && $data['lengkap'] && !empty($data['alternatif']);

$jumlah_barang = count($data['alternatif']);
$terisi = 0;
foreach ($data['alternatif'] as $alt) {
    foreach ($data['kriteria'] as $kri) {
        if (isset($data['nilai'][(int) $alt['id_alternatif']][(int) $kri['id_kriteria']])) {
            $terisi++;
        }
    }
}
$target = count($data['kriteria']) * $jumlah_barang;
$diubah = $conn->query('SELECT MAX(updated_at) AS t FROM penilaian')->fetch_assoc()['t'] ?? null;
$sesi = $conn->query('SELECT MAX(tanggal_hitung) AS tanggal FROM hasil')->fetch_assoc();
$terakhir_arsip = $conn->query('SELECT MAX(tanggal_hitung) AS t FROM hasil')->fetch_assoc()['t'] ?? null;
$belum_disimpan = $diubah && (!$terakhir_arsip || strtotime($diubah) > strtotime($terakhir_arsip));

function waktu_lalu(?string $waktu): string
{
    if (!$waktu) {
        return 'belum pernah';
    }
    $selisih = time() - strtotime($waktu);
    if ($selisih < 60) { return 'baru saja'; }
    if ($selisih < 3600) { return floor($selisih / 60) . ' menit lalu'; }
    if ($selisih < 86400) { return floor($selisih / 3600) . ' jam lalu'; }
    return floor($selisih / 86400) . ' hari lalu';
}

$peran_sekarang = $_SESSION['role'] ?? '';
$juara = $siap ? $data['urut'][0] : null;
$page_title = 'Hasil Perangkingan';
$page_desc = 'Peringkat alternatif hasil perhitungan SAW, beserta alasan tiap baris.';

include __DIR__ . '/../includes/header.php';
?>
<?php if (($_SESSION['role'] ?? '') === 'admin'): ?>
<div class="card mb-3">
    <div class="card-body d-flex flex-wrap align-items-center gap-3" style="padding:14px 18px">
        <span class="badge <?= $bobot['valid'] ? 'is-ok' : 'is-err' ?>">bobot <?= format_angka($bobot['total']) ?></span>
        <span class="badge <?= ($target > 0 && $terisi >= $target) ? 'is-ok' : 'is-warn' ?>">nilai <?= $terisi ?> dari <?= $target ?></span>
        <span class="small" style="color:var(--text-subtle)">diisi <?= e(waktu_lalu($diubah)) ?></span>
        <?php if ($belum_disimpan): ?>
            <span class="badge is-warn">belum disimpan</span>
        <?php endif; ?>
        <?php if ($sesi): ?>
            <span class="small" style="color:var(--text-subtle)">arsip terakhir
                <a href="<?= e($BASE_URL) ?>/pages/laporan.php?tanggal=<?= urlencode($sesi['tanggal']) ?>"><?= e(date('d-m-Y H:i', strtotime($sesi['tanggal']))) ?></a>
            </span>
        <?php endif; ?>
        <span class="ms-auto d-flex gap-2">
            <?php if (($_SESSION['role'] ?? '') === 'admin'): ?>
                <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/penilaian.php">Ubah nilai</a>
                <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/perhitungan.php">Lihat hitungan</a>
            <?php endif; ?>
            <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/cetak_urutan.php" target="_blank" rel="noopener">Cetak</a>
        </span>
    </div>
<?php endif; ?>

<?php if (!$siap): ?>
    <?php
    $belum = [];
    foreach ($data['alternatif'] as $alt) {
        $kosong = [];
        foreach ($data['kriteria'] as $kri) {
            if (!isset($data['nilai'][(int) $alt['id_alternatif']][(int) $kri['id_kriteria']])) {
                $kosong[] = $kri['kode_kriteria'];
            }
        }
        if ($kosong) {
            $belum[] = $alt['nama_barang'] . ' (' . implode(', ', $kosong) . ')';
        }
    }
    ?>
    <div class="card card-body">
        <strong class="d-block mb-2">Urutan belum tersedia</strong>
        <?php if ($jumlah_barang === 0): ?>
            <p class="mb-3" style="color:var(--text-muted)">
                Belum ada barang kulakan. Tambahkan barang beserta empat nilainya, lalu urutan langsung terbentuk.
            </p>
        <?php else: ?>
            <p class="mb-2" style="color:var(--text-muted)">
                <?= $bobot['valid'] ? 'Bobot sudah 1,0000.' : 'Bobot kriteria belum berjumlah 1,0000.' ?>
                <?= $belum ? 'Barang berikut belum punya nilai lengkap:' : 'Seluruh barang sudah punya nilai lengkap.' ?>
            </p>
        <?php endif; ?>
        <?php if ($belum): ?>
            <ul class="mb-3" style="color:var(--text-muted)">
                <?php foreach ($belum as $b): ?><li><?= e($b) ?></li><?php endforeach; ?>
            </ul>
        <?php endif; ?>
        <?php if (($_SESSION['role'] ?? '') === 'admin'): ?>
            <div class="d-flex gap-2">
                <a class="btn btn-primary btn-sm" href="<?= e($BASE_URL) ?>/pages/alternatif.php">Lengkapi di Daftar Kulakan</a>
                <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/penilaian.php">Isi nilai</a>
            </div>
        <?php endif; ?>
    </div>
<?php else: ?>
    <?php if ($peran_sekarang === 'pemilik'): ?>
        <div class="belanja-list">
            <?php foreach ($data['urut'] as $alt): $ida = (int) $alt['id_alternatif']; ?>
                <div class="check-row">
                    <span class="n" style="width:30px;height:30px;border-radius:8px;display:grid;place-items:center;font-size:14px;font-weight:600;background:var(--bg-subtle);color:var(--text-muted);flex:none">
                        <?= (int) $data['peringkat'][$ida] ?>
                    </span>
                    <span style="min-width:0">
                        <span class="belanja-name d-block"><?= e($alt['nama_barang']) ?></span>
                        <span class="belanja-sub"><?= e($alt['satuan']) ?></span>
                    </span>
                </div>
            <?php endforeach; ?>
        </div>
        <p class="small mt-3" style="color:var(--text-subtle)">
            Bawa halaman ini ke agen, atau tekan Cetak untuk membawa lembar kertasnya.
        </p>
    <?php else: ?>
    <div class="card">
        <div class="card-head">
            <div>
                <h2 class="card-title">Urutan belanja</h2>
                <p class="card-note">Alasan memakai label yang diisi saat menilai barang.</p>
            </div>
            <span class="small" style="color:var(--text-subtle)"><?= $jumlah_barang ?> barang</span>
        </div>
        <div class="table-wrap">
            <table class="tbl responsif">
                <thead>
                <tr>
                    <th style="width:76px">Peringkat</th>
                    <th>Barang</th>
                    <th>Alasan</th>
                    <th class="num" style="width:96px">Nilai</th>
                </tr>
                </thead>
                <tbody>
                <?php foreach ($data['urut'] as $alt): $ida = (int) $alt['id_alternatif']; ?>
                    <tr>
                        <td data-label="Peringkat"><span class="rank-badge <?= (int) $data['peringkat'][$ida] === 1 ? 'is-top' : '' ?>"><?= (int) $data['peringkat'][$ida] ?></span></td>
                        <td data-label="Barang">
                            <div class="an-name"><?= e($alt['nama_barang']) ?></div>
                            <div class="an-sub"><?= e($alt['satuan']) ?></div>
                        </td>
                        <td data-label="Alasan">
                            <?php
                            $alasan = label_alasan($data, $ida);
                            $nilai_v = (float) $data['preferensi'][$ida];
                            $sumbangan = [];
                            foreach ($data['kriteria'] as $kri) {
                                $idk = (int) $kri['id_kriteria'];
                                $sumbangan[$idk] = (float) ($data['terbobot'][$ida][$idk] ?? 0);
                            }
                            arsort($sumbangan);
                            $id_utama = array_key_first($sumbangan);
                            $nilai_utama = $sumbangan[$id_utama] ?? 0.0;
                            $porsi = $nilai_v > 0 ? $nilai_utama / $nilai_v * 100 : 0.0;
                            $nama_utama = '';
                            foreach ($data['kriteria'] as $kri) {
                                if ((int) $kri['id_kriteria'] === (int) $id_utama) {
                                    $nama_utama = $kri['nama_kriteria'];
                                }
                            }
                            ?>
                            <div class="small" style="line-height:1.5">
                                <?php foreach ($data['kriteria'] as $kri): $kode = (string) $kri['kode_kriteria']; ?>
                                    <?php if (isset($alasan[$kode])): ?>
                                        <span class="chip-alasan"><b><?= e($kri['nama_kriteria']) ?>:</b> <?= e($alasan[$kode]['label']) ?></span>
                                    <?php endif; ?>
                                <?php endforeach; ?>
                            </div>
                            <div class="an-why" data-label="Penyumbang terbesar">
                                Paling menentukan: <?= e($nama_utama) ?>
                                <?= format_angka($nilai_utama) ?> dari <?= format_angka($nilai_v) ?>
                                (<?= number_format($porsi, 0, ',', '.') ?> persen)
                            </div>
                        </td>
                        <td class="num fw-semibold" data-label="Nilai"><?= format_angka($data['preferensi'][$ida]) ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <div class="card-body small" style="border-top:1px solid var(--border);color:var(--text-muted)">
            Urutan ini bukan daftar belanja terpilih. Pemilik memutuskan sendiri sampai barang mana yang dibeli.
        </div>
    </div>
    <?php endif; ?>
<?php endif; ?>
<?php include __DIR__ . '/../includes/footer.php'; ?>
