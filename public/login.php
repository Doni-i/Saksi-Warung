<?php
require_once __DIR__ . '/../config/koneksi.php';

if (!empty($_SESSION['id_user'])) {
    redirect_to('/index.php');
}

function buat_captcha(): array
{
    $a = random_int(2, 9);
    $b = random_int(2, 9);
    $_SESSION['captcha_jawab'] = $a + $b;
    $_SESSION['captcha_waktu'] = time();
    return [$a, $b];
}

$pesan = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $username = trim((string) ($_POST['username'] ?? ''));
    $password = (string) ($_POST['password'] ?? '');
    $jawab = (int) ($_POST['captcha'] ?? -1);

    if ($username === '' || $password === '') {
        $pesan = 'Nama pengguna dan kata sandi wajib diisi.';
    } elseif (!$auth->captchaSah($jawab)) {
        $pesan = 'Jawaban hitung belum tepat atau sudah kedaluwarsa.';
    } else {
        $user = $auth->masuk($username, $password);
        if ($user) {
            set_flash('success', 'Selamat datang, ' . $user['nama_lengkap'] . '.');
            redirect_to('/index.php');
        }
        $pesan = 'Nama pengguna atau kata sandi tidak sesuai.';
    }
}

[$angka_a, $angka_b] = $auth->buatCaptcha();
?>
<!doctype html>
<html lang="id" data-bs-theme="light">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Masuk &middot; <?= e(APP_NAME) ?></title>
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
<div class="auth">
    <section class="auth-side">
        <div class="brand" style="padding:0">
            <span class="brand-mark">SW</span>
            <div>
                <div class="brand-name"><?= e(APP_NAME) ?></div>
                <div class="brand-sub">Prioritas belanja</div>
            </div>
        </div>

        <div class="auth-panel">
            <div class="auth-lead">Empat pertimbangan, satu urutan belanja.</div>
            <p class="auth-body">
                Ketersediaan barang di rak, cepat atau lambatnya barang laku, harga kulakan,
                dan peran barang bagi produk utama. Keempatnya ditimbang, lalu keluar satu
                urutan barang yang perlu dibeli lebih dahulu.
            </p>
        </div>

        <div class="small" style="color:var(--text-subtle)">
            Sistem penunjang keputusan untuk usaha kecil
        </div>
    </section>

    <section class="auth-form">
        <div class="auth-card">
            <h1 class="page-title">Masuk</h1>
            <p class="page-desc mb-4">Gunakan akun pengelola atau pemilik usaha.</p>

            <?php if ($pesan): ?>
                <div class="notice notice-err"><?= e($pesan) ?></div>
            <?php endif; ?>

            <form method="post" autocomplete="off"><?= csrf_field() ?>
                <div class="field">
                    <label for="username">Nama pengguna</label>
                    <input class="input" id="username" name="username" required autofocus autocomplete="username">
                </div>
                <div class="field">
                    <label for="password">Kata sandi</label>
                    <input class="input" id="password" name="password" type="password" required autocomplete="current-password">
                </div>
                <div class="field">
                    <label for="captcha">
                        Berapa <span data-a="<?= $angka_a ?>"><?= $angka_a ?></span> + <span data-b="<?= $angka_b ?>"><?= $angka_b ?></span> ?
                    </label>
                    <input class="input" id="captcha" name="captcha" type="number" inputmode="numeric"
                           autocomplete="off" required placeholder="Tulis hasilnya">
                </div>
                <button class="btn btn-primary btn-block" type="submit" style="height:36px;margin-top:6px">Masuk</button>
            </form>

            <p class="auth-foot">
                Pengelola mengisi pertimbangan dan penilaian. Pemilik usaha melihat hasil dan mencetak laporan.
                Soal hitung di atas berlaku percobaan ini saja.
            </p>
        </div>
    </section>
</div>
</body>
</html>
