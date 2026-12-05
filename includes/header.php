<?php
/** @var string|null $page_title */
/** @var string|null $page_desc */
/** @var string|null $crumb */
$page_title = $page_title ?? APP_NAME;
$page_desc = $page_desc ?? null;
$crumb = $crumb ?? null;
$flash = ambil_flash();
$peran = $_SESSION['role'] ?? '';
$nama = $_SESSION['nama_lengkap'] ?? '';
$inisial = strtoupper(mb_substr(trim($nama), 0, 1));
$halaman = basename($_SERVER['SCRIPT_NAME'] ?? '');

$menu_utama = [
    ['label' => 'Hasil Perangkingan', 'file' => 'index.php', 'path' => '/index.php', 'ikon' => 'grid'],
    ['label' => 'Data Penilaian', 'file' => 'penilaian.php', 'path' => '/pages/penilaian.php', 'ikon' => 'pen'],
    ['label' => 'Perhitungan SAW', 'file' => 'perhitungan.php', 'path' => '/pages/perhitungan.php', 'ikon' => 'sigma'],
    ['label' => 'Laporan', 'file' => 'laporan.php', 'path' => '/pages/laporan.php', 'ikon' => 'doc'],
];
$menu_master = [
    ['label' => 'Data Kriteria', 'file' => 'kriteria.php', 'path' => '/pages/kriteria.php', 'ikon' => 'list'],
    ['label' => 'Data Sub Kriteria', 'file' => 'sub_kriteria.php', 'path' => '/pages/sub_kriteria.php', 'ikon' => 'sliders'],
    ['label' => 'Data Alternatif', 'file' => 'alternatif.php', 'path' => '/pages/alternatif.php', 'ikon' => 'box'],
];

function ikon(string $nama): string
{
    $p = [
        'grid' => '<rect x="2.5" y="2.5" width="5" height="5" rx="1"/><rect x="10.5" y="2.5" width="5" height="5" rx="1"/><rect x="2.5" y="10.5" width="5" height="5" rx="1"/><rect x="10.5" y="10.5" width="5" height="5" rx="1"/>',
        'cart' => '<path d="M2 3h2l1.5 8.5h9L16 5H5"/><circle cx="6.5" cy="14" r="1.2"/><circle cx="13" cy="14" r="1.2"/>',
        'sigma' => '<path d="M13 3H4l4.5 6L4 15h9"/>',
        'doc' => '<path d="M4 2.5h6l3 3v10H4z"/><path d="M10 2.5v3h3"/><path d="M6.5 9h5M6.5 12h5"/>',
        'list' => '<path d="M6 4h10M6 9h10M6 14h10"/><circle cx="3" cy="4" r="1"/><circle cx="3" cy="9" r="1"/><circle cx="3" cy="14" r="1"/>',
        'sliders' => '<path d="M4 3v14M12 3v14M2 6h4M10 11h4"/>',
        'box' => '<path d="M2.5 6.5 9 3l6.5 3.5v7L9 17l-6.5-3.5z"/><path d="M2.5 6.5 9 10l6.5-3.5M9 10v7"/>',
        'pen' => '<path d="M3 13.5 12.5 4l2.5 2.5L5.5 16H3z"/><path d="M11 5.5 13.5 8"/>',
        'target' => '<circle cx="9" cy="9" r="6"/><circle cx="9" cy="9" r="2.2"/><path d="M9 1v2.5M9 14.5V17M1 9h2.5M14.5 9H17"/>',
    ];
    $body = $p[$nama] ?? $p['grid'];
    return '<svg viewBox="0 0 18 18" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' . $body . '</svg>';
}
?>
<!doctype html>
<html lang="id" data-bs-theme="light">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title><?= e($page_title) ?> &middot; <?= e(APP_NAME) ?></title>
    <link rel="icon" href="<?= e($BASE_URL) ?>/favicon.svg" type="image/svg+xml">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/bootstrap.min.css">
    <link rel="stylesheet" href="<?= e($BASE_URL) ?>/assets/css/app.css?v=<?= e(CSS_V) ?>">
    <script>
        (function () {
            var t = localStorage.getItem('saksi-tema');
            document.documentElement.setAttribute('data-bs-theme', t === 'dark' ? 'dark' : 'light');
        })();
    </script>
</head>
<body>
<div class="shell">
    <aside class="sidebar no-print">
        <div class="brand">
            <span class="brand-mark">SW</span>
            <div>
                <div class="brand-name"><?= e(APP_NAME) ?></div>
                <div class="brand-sub">Prioritas belanja</div>
            </div>
        </div>

        <div class="nav-label">Utama</div>
        <?php foreach ($menu_utama as $item): ?>
            <a class="nav-item <?= $halaman === $item['file'] ? 'is-active' : '' ?>" href="<?= e($BASE_URL . $item['path']) ?>">
                <span class="dot"></span><?= ikon($item['ikon']) ?><?= e($item['label']) ?>
            </a>
        <?php endforeach; ?>

        <?php if ($peran === 'admin'): ?>
            <div class="nav-label">Data master</div>
            <?php foreach ($menu_master as $item): ?>
                <a class="nav-item <?= $halaman === $item['file'] ? 'is-active' : '' ?>" href="<?= e($BASE_URL . $item['path']) ?>">
                    <span class="dot"></span><?= ikon($item['ikon']) ?><?= e($item['label']) ?>
                </a>
            <?php endforeach; ?>
        <?php endif; ?>

        <div class="sidebar-foot">
            <div class="who">
                <span class="who-avatar"><?= e($inisial) ?></span>
                <span style="min-width:0">
                    <span class="who-name d-block text-truncate"><?= e($nama) ?></span>
                    <span class="who-role"><?= e($peran) ?></span>
                </span>
                <button class="btn btn-icon btn-sm ms-auto" type="button" id="tombolTema" title="Mode terang atau gelap" aria-label="Ganti mode terang atau gelap">
                    <svg viewBox="0 0 18 18" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"><circle cx="9" cy="9" r="6.2"/><path d="M9 2.8v12.4a6.2 6.2 0 0 0 0-12.4z" fill="currentColor" stroke="none"/></svg>
                </button>
            </div>
            <a class="nav-item" href="<?= e($BASE_URL) ?>/logout.php">
                <span class="dot"></span>
                <svg viewBox="0 0 18 18" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M11.5 5V3.5H3.5v11h8V13"/><path d="M7.5 9h8m0 0-2.2-2.2M15.5 9l-2.2 2.2"/></svg>
                Keluar
            </a>
        </div>
    </aside>

    <div class="main">
        <header class="topbar no-print">
            <div class="crumb">
                <span><?= e(APP_NAME) ?></span>
                <span aria-hidden="true">/</span>
                <b><?= e($crumb ?? $page_title) ?></b>
            </div>
            <div class="topbar-actions">
                <?php if ($peran === 'admin'): ?>
                    <a class="btn btn-secondary btn-sm" href="<?= e($BASE_URL) ?>/pages/penilaian.php">Isi kondisi rak</a>
                <?php endif; ?>
                <a class="btn btn-primary btn-sm" href="<?= e($BASE_URL) ?>/pages/cetak_urutan.php" target="_blank" rel="noopener">Cetak urutan</a>
            </div>
        </header>

        <main class="content">
            <div class="band">
            <div class="page-head">
                <div>
                    <h1 class="page-title"><?= e($page_title) ?></h1>
                    <?php if ($page_desc): ?><p class="page-desc"><?= e($page_desc) ?></p><?php endif; ?>
                </div>
                <?php if (!empty($page_action)): ?><?= $page_action ?><?php endif; ?>
            </div>
            </div>

            <?php if ($flash): ?>
                <?php $kelas_flash = ['success' => 'ok', 'danger' => 'err', 'warning' => 'warn', 'info' => 'info'][$flash['type']] ?? 'info'; ?>
                <div class="notice notice-<?= e($kelas_flash) ?> no-print"><?= e($flash['message']) ?></div>
            <?php endif; ?>
